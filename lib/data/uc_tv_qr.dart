import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/pan_qr_http.dart';
import 'package:m3_catvod/catvod/uc_tv_auth.dart';
import 'package:m3_catvod/data/pan_qr_provider.dart';

/// UC 浏览器的电视端扫码授权。
///
/// 它和 [uc] 的网页 Cookie 是两套独立授权：网页 Cookie 只服务账号索引与普通
/// 网盘接口；Guard 的 UC 电视接口必须同时持有官方 access_token /
/// refresh_token / device_id。这里只走 UC 官方开放接口，绝不把网页 Cookie
/// 当 Bearer Token。
class UcTvQrProvider implements PanQrProvider {
  UcTvQrProvider({
    UcTvAuthClient? client,
    UcTvCredentialsStore? store,
    DateTime Function()? now,
  }) : _client = client ?? UcTvAuthClient(),
       _store = store ?? UcTvCredentialsStore(),
       _now = now ?? DateTime.now;

  final UcTvAuthClient _client;
  final UcTvCredentialsStore _store;
  final DateTime Function() _now;

  final Set<String> _cancelled = <String>{};
  final Map<String, PanQrUpdate> _terminal = <String, PanQrUpdate>{};

  @override
  String get id => 'ucTv';

  @override
  String get label => 'UC 浏览器';

  @override
  PanQrCapability get capability => PanQrCapability.nativeQr;

  @override
  PanQrEngine get engine => PanQrEngine.native;

  @override
  Future<PanQrChallenge> request() async {
    final String deviceId;
    try {
      deviceId = await _store.deviceId();
    } on UcTvAuthException catch (error) {
      debugPrint('UC TV QR device id failed: ${error.runtimeType}');
      throw UcTvAuthException(
        error.stage,
        error.detail,
        userMessage: '读取 UC 电视端设备标识失败，请重试',
      );
    }
    try {
      final UcTvQrTicket ticket = await _client.requestQrCode(
        deviceId: deviceId,
      );
      return PanQrChallenge(
        providerId: id,
        token: ticket.queryToken,
        payload: '',
        qrImageBytes: ticket.imageBytes,
        expiresAt:
            _now().millisecondsSinceEpoch +
            const Duration(minutes: 3).inMilliseconds,
        data: <String, String>{'device_id': deviceId},
        scanHint: '请使用 UC 浏览器 App 扫码，并在手机上确认电视端登录',
      );
    } on UcTvAuthException catch (error) {
      debugPrint(
        'UC TV QR request failed stage=${error.stage} detail=${error.detail}',
      );
      throw UcTvAuthException(
        error.stage,
        error.detail,
        userMessage: '获取 UC 浏览器二维码失败，请检查网络后重试',
      );
    }
  }

  @override
  Future<PanQrUpdate> poll(PanQrChallenge challenge) async {
    if (_cancelled.contains(challenge.token)) {
      return const PanQrUpdate(state: PanQrState.cancelled, message: '已取消');
    }
    final PanQrUpdate? previous = _terminal[challenge.token];
    if (previous != null) {
      return previous;
    }
    if (challenge.expiresAt > 0 &&
        _now().millisecondsSinceEpoch > challenge.expiresAt) {
      const PanQrUpdate expired = PanQrUpdate(
        state: PanQrState.expired,
        message: '二维码已过期，请刷新',
      );
      _terminal[challenge.token] = expired;
      return expired;
    }

    final String deviceId = challenge.data['device_id'] ?? '';
    if (deviceId.isEmpty) {
      return _finish(
        challenge,
        const PanQrUpdate(
          state: PanQrState.failed,
          message: '二维码挑战缺少设备信息，请刷新后重试',
        ),
      );
    }
    try {
      final String? code = await _client.pollCode(
        queryToken: challenge.token,
        deviceId: deviceId,
      );
      if (code == null) {
        return const PanQrUpdate(state: PanQrState.pending);
      }
      final UcTvSession session = await _client.exchangeCode(
        code: code,
        deviceId: deviceId,
      );
      final UcTvProbeResult probe = await _client.probe(session);
      if (probe.state != UcTvProbeState.valid) {
        return _finish(
          challenge,
          PanQrUpdate(
            state: PanQrState.failed,
            message: probe.state == UcTvProbeState.expired
                ? 'UC 电视端登录态校验未通过，请重新扫码'
                : '暂时无法确认 UC 电视端登录态，请检查网络后重试',
          ),
        );
      }
      try {
        await _store.save(session);
        final UcTvSession? readBack = await _store.load();
        if (readBack != session) {
          debugPrint('UC TV QR save failed stage=readback');
          return _finish(
            challenge,
            const PanQrUpdate(
              state: PanQrState.failed,
              message: '保存后读取 UC 电视端授权失败，请重试',
            ),
          );
        }
      } on UcTvAuthException catch (error) {
        debugPrint(
          'UC TV QR save failed stage=${error.stage} detail=${error.detail}',
        );
        return _finish(
          challenge,
          const PanQrUpdate(
            state: PanQrState.failed,
            message: '保存 UC 电视端授权失败，请重试',
          ),
        );
      }
      debugPrint(
        'PAN QR saved provider=ucTv accessLen=${session.accessToken.length} '
        'refreshLen=${session.refreshToken.length} '
        'expiresAt=${session.expiresAt} deviceLen=${session.deviceId.length}',
      );
      return _finish(
        challenge,
        const PanQrUpdate(state: PanQrState.authorized, message: 'UC 电视端授权成功'),
      );
    } on UcTvAuthException catch (error) {
      debugPrint(
        'UC TV QR poll failed stage=${error.stage} detail=${error.detail}',
      );
      return _finish(
        challenge,
        PanQrUpdate(
          state: PanQrState.failed,
          message: error.stage == 'poll'
              ? 'UC 浏览器二维码状态查询失败，请刷新后重试'
              : 'UC 电视端授权失败，请重试',
        ),
      );
    } on PanQrHttpException catch (error) {
      debugPrint('UC TV QR poll http failed: ${error.runtimeType}');
      return _finish(
        challenge,
        const PanQrUpdate(
          state: PanQrState.failed,
          message: 'UC 电视端授权请求失败，请稍后重试',
        ),
      );
    } on TimeoutException {
      return _finish(
        challenge,
        const PanQrUpdate(
          state: PanQrState.failed,
          message: 'UC 电视端授权请求超时，请重试',
        ),
      );
    } catch (error) {
      debugPrint('UC TV QR poll failed: ${error.runtimeType}');
      return _finish(
        challenge,
        const PanQrUpdate(
          state: PanQrState.failed,
          message: 'UC 电视端授权请求失败，请稍后重试',
        ),
      );
    }
  }

  PanQrUpdate _finish(PanQrChallenge challenge, PanQrUpdate update) {
    if (update.terminal) {
      _terminal[challenge.token] = update;
    }
    return update;
  }

  @override
  Future<void> cancel(PanQrChallenge challenge) async {
    _cancelled.add(challenge.token);
  }

  @override
  Future<bool> hasCredential() async {
    try {
      final UcTvSession? session = await _store.load();
      return session?.isComplete ?? false;
    } on UcTvAuthException catch (error) {
      debugPrint('UC TV QR credential read failed: ${error.detail}');
      return false;
    }
  }

  @override
  Future<void> signOut() => _store.clear();
}
