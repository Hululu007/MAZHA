import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:m3_catvod/app.dart';
import 'package:m3_catvod/common/poster_palette.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/pan_account_store.dart';
import 'package:m3_catvod/catvod/quark_pan.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/config/app_config.dart';
import 'package:m3_catvod/dev/compat_sweep.dart';
import 'package:m3_catvod/dev/legacy_probe.dart';
import 'package:m3_catvod/dev/kernel_selftest.dart';
import 'package:m3_catvod/dev/player_proto/proto_entry.dart';
import 'package:m3_catvod/diag/proxy_diag_channel.dart';
import 'package:m3_catvod/diag/diag_export.dart';
import 'package:m3_catvod/diag/frame_stats.dart';
import 'package:m3_catvod/diag/diag_settings.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/diag/perf_probe.dart';
import 'package:m3_catvod/providers/history_providers.dart';
import 'package:m3_catvod/providers/playback_providers.dart';
import 'package:m3_catvod/providers/subtitle_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/providers/single_file_sources.dart';
import 'package:m3_catvod/data/device_identity.dart';
import 'package:m3_catvod/data/favorites.dart';
import 'package:m3_catvod/data/subscription_ids.dart';
import 'package:m3_catvod/data/tombstones.dart';
import 'package:m3_catvod/data/watchlist.dart';
import 'package:m3_catvod/tvbox/config_source_manager.dart';
import 'package:m3_catvod/tvbox/trusted_proxy_policy.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_controller.dart';
import 'package:m3_catvod/ui/interaction/spider_interaction_controller.dart';

/// 进程入口。
///
/// 这个 App 是**壳**：启动时不带任何内置订阅源，只把内核初始化好、
/// 把用户之前保存的订阅地址读回来；有源才解析，没源就显示添加引导。
void main(List<String> args) {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // B2：主 Isolate 响应度量（事件循环滞后看门狗），只在新进程启动一次。
    PerfProbe.instance.startWatchdog();
    // P11：滚动/转场的真实帧耗时。只有带 --dart-define=M3_FRAME_STATS=true
    // 构建时才采集，正式包不挂这条回调。
    FrameStats().start();

    // 全局沉浸：内容画到状态栏/手势条底下，两个条都透明。
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        systemNavigationBarColor: Color(0x00000000),
        systemNavigationBarDividerColor: Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
      ),
    );

    FlutterError.onError = (details) {
      debugPrint('flutter error: ${details.exception}');
      final String trace = (details.stack ?? StackTrace.empty).toString();
      debugPrint('flutter stack: ${trace.split('\n').take(14).join(' | ')}');
    };

    // UI-1 设计原型：只有 --dart-define=M3_UI_PROTO=true 才进，正式包恒为 false。
    if (kPlayerProto) {
      runApp(const M3PlayerProtoApp());
      return;
    }

    final container = ProviderContainer();

    // P10-F F6: explicit trusted-proxy policy (disabled by default). Default
    // strict SSRF/DNS checks remain in force when it is off or invalid.
    await TrustedProxyPolicyStore().load();

    // 用户自己填的订阅源（SharedPreferences）
    await container.read(subscriptionListProvider.notifier).load();
    await container.read(appearanceProvider.notifier).load();
    await container.read(playbackSettingsProvider.notifier).load();
    await container.read(subtitleSettingsProvider.notifier).load();
    await container.read(watchHistoryProvider.notifier).load();
    // 追剧列表在启动时就读取：'我的' 页那一行要显示真实关注数，
    // 以前只在打开追剧页时才 load，开机瞬间会把 4 部说成 0 部。
    await container.read(watchlistStoreProvider.notifier).load();
    // 单文件站源要在首轮解析前就绪，否则启动那次 applyConfig 里没有它们，
    // 界面上有、内核里没有（真机 2047 复现：sites=49 而不是 50）。
    await container.read(singleFileSourcesProvider.notifier).load();

    // P11: restore the local Quark session once before the first frame. The
    // network probe runs in the background and only an explicit auth failure
    // clears the stored credential (transient network errors keep it).
    await QuarkCredential.load();
    unawaited(QuarkCredential.validateSession());

    // 阶段 D P0：设备身份必须在**任何**数据动作之前就位 ——
    // 备份导出、同步设备清单、墓碑 confirmedBy 三处共用同一个值；
    // 旧实现只在写墓碑时懒生成，导致没删过东西的设备导出包 deviceId 为空。
    await container.read(deviceIdProvider.notifier).ensure();

    // 阶段 D：收藏与墓碑要在首屏之前就绪 —— 墓碑没读到，被删掉的条目
    // 会在下一次同步里被远端旧数据复活（C3 的硬要求）。
    await container.read(tombstonesProvider.notifier).load();
    await container.read(favoritesProvider.notifier).load();
    await container.read(subscriptionIdsProvider.notifier).load();

    // 站源健康度（SOURCE-P2-06-2.2）：必须在首批搜索之前恢复，
    // 否则上次运行判定为 unhealthy 的源会在冷启动第一轮又被放进来。
    final health = container.read(sourceHealthProvider);
    await health.restore();
    debugPrint(
      'AGG health boot reason=${health.lastRestoreReason} '
      'auto=${health.restoredAutoCount} manual=${health.restoredManualCount} '
      'dropped=${health.droppedAutoCount} records=${health.recordCount}',
    );

    // CatVodSpider 内核：只有 Android 有 native 侧，其它平台走纯 UI 预览
    if (defaultTargetPlatform == TargetPlatform.android) {
      await CatVodApi.instance.init(cacheDir: (await catVodCacheDir()).path);
      if (kCompatSweep || const bool.fromEnvironment('M3_P14_QA')) {
        try {
          await CatVodApi.instance.setAutoProbeEnabled(false);
        } on Object catch (error) {
          debugPrint('compat sweep: disable auto probe failed: $error');
        }
      }
    }
    container.read(catVodReadyProvider.notifier).markReady();

    unawaited(PosterPalette.restore());
    // P2-08B2-1：代理诊断事件（master/variant/segment）。通道不可用时静默，不影响播放。
    ProxyDiagChannel.start();
    // P2-08B2-2：诊断总开关（默认沿用开启）+ 清理上一次导出的临时文件。
    await DiagSettings.load();
    unawaited(DiagExport.cleanupDiagExports());
    // S6-2 诊断：只有 --dart-define=M3_LEGACY_PROBE=true 才点火，正式包恒为 false。
    // S11 内核自检：只有 --dart-define=M3_KERNEL_SELFTEST=true 才点火，正式包恒为 false。
    if (kKernelSelfTest) {
      unawaited(
        Future<void>.delayed(const Duration(seconds: 6), runKernelSelfTest),
      );
    }
    if (kLegacyProbe) {
      unawaited(
        Future<void>.delayed(const Duration(seconds: 8), runLegacyProbe),
      );
    }
    CatVodApi.instance.setGuardInteractionHandler(
      SiteInteractionController.instance.handleEvent,
    );
    CatVodApi.instance.setSpiderDialogHandler(
      SpiderInteractionController.instance.handleEvent,
    );
    runApp(
      UncontrolledProviderScope(
        container: container,
        child: const M3CatVodApp(),
      ),
    );
    unawaited(CatVodApi.instance.setPresentationReady());
    // P14-QA 验收构建：延时给首页/详情足够加载时间后，触发 Guard 自己的真实
    // 取码流程（不是模拟二维码）；正式构建不包含此 dart-define，永远不会走。
    if (const bool.fromEnvironment('M3_P14_QA') &&
        defaultTargetPlatform == TargetPlatform.android) {
      unawaited(
        Future<void>.delayed(const Duration(seconds: 40), () async {
          try {
            const String qaScenario = String.fromEnvironment(
              'M3_P14_QA_SCENARIO',
              defaultValue: 'guard',
            );
            if (qaScenario == 'spider') {
              final bool ok = await CatVodApi.instance.qaTriggerSpiderDialog();
              debugPrint('P14 QA spider dialog trigger ok=$ok');
              return;
            }
            const String qaMode = String.fromEnvironment(
              'M3_P14_QA_MODE',
              defaultValue: 'login',
            );
            const String qaProvider = String.fromEnvironment(
              'M3_P14_QA_PROVIDER',
              defaultValue: 'quark',
            );
            if (qaProvider == 'quark' && qaMode == 'accelerate') {
              // 首页还没有进入 player()，Guard 注入尚未发生。QA 只把已保存的
              // 夸克凭据进程内交给内核，复现 Guard 自己的“再扫一次加速”分支；
              // 不改持久化凭据、不把 cookie 写日志。
              final PanAccountStore accounts = PanAccountStore();
              String cookie =
                  await accounts.readActiveCredential('quark') ?? '';
              if (cookie.isEmpty) cookie = QuarkCredential.cookie.trim();
              if (cookie.isNotEmpty) {
                await CatVodApi.instance.setPanCookie('quark', cookie);
              }
              debugPrint('P14 QA quark credential ready=${cookie.isNotEmpty}');
            }
            final ok = await CatVodApi.instance.qaTriggerGuardQr(
              '玩偶',
              mode: qaMode,
              provider: qaProvider,
            );
            debugPrint('P14 QA guard QR trigger ok=$ok provider=$qaProvider');
          } on Object catch (error) {
            debugPrint('P14 QA guard QR trigger failed: $error');
          }
        }),
      );
    }
    if (kCompatSweep) {
      unawaited(
        Future<void>.delayed(
          const Duration(seconds: 2),
          () => runCompatSweep(container),
        ),
      );
    }
    // P10-F F1/F5: validate and refresh enabled config sources after network
    // recovery. Cached valid configs stay active while offline.
    unawaited(() async {
      try {
        final ConfigSourceManager manager = await container.read(
          configSourceManagerProvider.future,
        );
        final String? activeUrl = container
            .read(subscriptionListProvider)
            .activeUrl;
        ConfigSourceAutoRefresher(
          manager,
          onRefreshed: () async {
            await container.read(activeSourceProvider.notifier).reloadCurrent();
          },
        ).start(activeUrl: activeUrl);
      } on Object catch (error) {
        debugPrint('config auto refresh unavailable: $error');
      }
    }());
  }, (error, stack) => debugPrint('uncaught: $error\n$stack'));
}
