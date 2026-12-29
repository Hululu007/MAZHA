package com.m3catvod.catvod;

import android.os.Handler;
import android.os.Looper;
import android.os.Message;
import android.util.Log;

import java.lang.reflect.Field;

/**
 * P14：截获 Guard 自己的扫码/加速系统 Toast，让它们只由统一展示层呈现。
 *
 * <p>Guard 的 {@code InitOrigin.show} 把 Toast 投递到自己的主线程 Handler；二维码
 * 对话框则仍由 Guard 自己创建。这里仅替换该 Handler 对「站源扫码/加速提示」的分发：
 * 其他 Toast 原样交给原 Looper，不改 Guard 的二维码获取、轮询、字段或关闭回调。
 * 被吞掉的提示由 {@code GuardInteractionBridge} 在统一的 Flutter 面板中展示。
 * 夸克、UC、百度、阿里等 Guard Provider 的提示模板共用「扫码 + Doh/DNS」特征，
 * 因此按提示内容而不是单一 Provider 名称判断。</p>
 */
public final class GuardToastRouter extends Handler {
    private static final String TAG = "M3CatVod";
    private static final String GUARD_PACKAGE = "com.github.catvod.spider.";
    private static final GuardToastRouter INSTANCE = new GuardToastRouter();

    private GuardToastRouter() {
        super(Looper.getMainLooper());
    }

    /**
     * 把某个 Guard 类加载器中的 InitOrigin 主线程 Handler 换成当前路由。
     * 同一个加载器重复调用保持幂等；失败只记录，不改变 Guard 流程。
     */
    public static boolean install(ClassLoader loader) {
        if (loader == null) return false;
        try {
            Class<?> initClass = Class.forName("com.github.catvod.spider.InitOrigin", true, loader);
            Field field = initClass.getDeclaredField("SN");
            if (!Handler.class.isAssignableFrom(field.getType())) {
                Log.i(TAG, "P14 guard toast router skipped: SN is not a Handler");
                return false;
            }
            Object instance = initClass.getMethod("get").invoke(null);
            if (instance == null) return false;
            field.setAccessible(true);
            if (field.get(instance) == INSTANCE) return true;
            field.set(instance, INSTANCE);
            Log.i(TAG, "P14 guard toast router installed");
            return true;
        } catch (Throwable error) {
            Log.i(TAG, "P14 guard toast router failed: "
                    + error.getClass().getSimpleName() + " " + error.getMessage());
            return false;
        }
    }

    @Override
    public void dispatchMessage(Message msg) {
        Runnable callback = msg.getCallback();
        String text = callback == null ? null : toastText(callback);
        if (isProviderQrHint(text)) {
            // 二维码原文由 Guard 自己生成并回调；这里只不把重复提示画到系统层。
            Log.i(TAG, "P14 guard toast suppressed");
            return;
        }
        super.dispatchMessage(msg);
    }

    /** 只读取 Guard toast runnable 的文本字段，不调用/不修改它的 run()。 */
    private static String toastText(Runnable callback) {
        String name = callback.getClass().getName();
        if (!name.startsWith(GUARD_PACKAGE)) return null;
        if (!name.contains("Runnable") && !name.contains("InitOrigin")) return null;
        try {
            Class<?> type = callback.getClass();
            while (type != null && type != Object.class) {
                for (Field field : type.getDeclaredFields()) {
                    if (field.getType() != String.class) continue;
                    field.setAccessible(true);
                    Object value = field.get(callback);
                    if (value instanceof String && isProviderQrHint((String) value)) {
                        return (String) value;
                    }
                }
                type = type.getSuperclass();
            }
        } catch (Throwable ignored) {
            // 第三方类结构差异只意味着不吞这条 toast，不能影响 Guard 主流程。
        }
        return null;
    }

    private static boolean isProviderQrHint(String text) {
        if (text == null) return false;
        if (!(text.contains("扫码登录") || text.contains("再扫一次"))) return false;
        if (!(text.contains("Doh或DNS") || (text.contains("Doh") && text.contains("DNS")))) {
            return false;
        }
        String[] providers = {"夸克", "UC", "百度", "阿里", "优汐", "夸父", "嘟嘟", "网盘"};
        for (String provider : providers) {
            if (text.contains(provider)) return true;
        }
        return false;
    }
}
