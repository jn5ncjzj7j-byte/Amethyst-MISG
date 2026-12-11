package net.kdt.pojavlaunch;

public final class AmethystSDLNative {
    static {
        String bundlePath = System.getenv("BUNDLE_PATH");
        if (bundlePath == null || bundlePath.isEmpty()) {
            throw new UnsatisfiedLinkError("BUNDLE_PATH is not set; cannot load Amethyst native bridge");
        }
        System.load(bundlePath + "/AngelAuraAmethyst");
    }

    private AmethystSDLNative() {
    }

    public static native void nativePrepare();
    public static native void nativeLoaded();
    public static native boolean nativeInit(long functionAddress, int flags);
    public static native boolean nativeInitSubSystem(long functionAddress, int flags);
    public static native long nativeCreateWindow(long functionAddress, long title, int w, int h, long flags);
    public static native long nativeCreateWindowWithProperties(long functionAddress, int props);
    public static native void nativeAttachWindow(long sdlWindow, long uiWindow);
    public static native long nativeInvokeOnMain(long functionAddress, long a0, long a1, long a2, long a3);
    public static native void nativeRegisterInput(Class<?> callbackClass);
    public static native void nativeSetGrabbing(boolean grabbing);
    public static native void nativeSetControllerPassthrough(boolean passthrough);
    public static native String nativeLastMainError();
    public static native boolean nativeIsBackground();
}
