"""Configure generated Flutter platform projects for SADA."""
from pathlib import Path
import plistlib
import re

manifest = Path("android/app/src/main/AndroidManifest.xml")
if manifest.exists():
    text = manifest.read_text(encoding="utf-8")
    permissions = [
        "android.permission.INTERNET",
        "android.permission.RECORD_AUDIO",
        "android.permission.CAMERA",
    ]
    for permission in permissions:
        if permission not in text:
            position = text.index(">") + 1
            text = text[:position] + '\n    <uses-permission android:name="' + permission + '" />' + text[position:]
    manifest.write_text(text, encoding="utf-8")

gradle = Path("android/app/build.gradle.kts")
if gradle.exists():
    text = gradle.read_text(encoding="utf-8")
    text = text.replace("minSdk = flutter.minSdkVersion", "minSdk = 24")
    gradle.write_text(text, encoding="utf-8")

project = Path("ios/Runner.xcodeproj/project.pbxproj")
if project.exists():
    text = project.read_text(encoding="utf-8")
    text = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;",
                  "IPHONEOS_DEPLOYMENT_TARGET = 15.6;", text)
    project.write_text(text, encoding="utf-8")

for platform in ("ios", "macos"):
    path = Path(platform) / "Runner" / "Info.plist"
    if path.exists():
        data = plistlib.loads(path.read_bytes())
        data["NSMicrophoneUsageDescription"] = "يستخدم صدى الميكروفون لتسجيل الصوت الذي تختاره."
        data["NSCameraUsageDescription"] = "تُستخدم الكاميرا لمسح رموز دعوة الأصدقاء."
        path.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_XML))

for path in Path("macos/Runner").glob("*.entitlements"):
    data = plistlib.loads(path.read_bytes())
    data["com.apple.security.device.audio-input"] = True
    data["com.apple.security.device.camera"] = True
    data["com.apple.security.network.client"] = True
    path.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_XML))

# Recent MSVC toolsets require this compatibility define for the notifications plugin.
windows_cmake = Path("windows/CMakeLists.txt")
if windows_cmake.exists():
    text = windows_cmake.read_text(encoding="utf-8")
    define = "_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS"
    if define not in text:
        text = re.sub(r"(project\([^\n]+\))", r"\1\nadd_compile_definitions(" + define + ")", text, count=1)
        windows_cmake.write_text(text, encoding="utf-8")

# Flutter Local Notifications requires Java library desugaring on Android.
if gradle.exists():
    text = gradle.read_text(encoding="utf-8")
    if "isCoreLibraryDesugaringEnabled" not in text:
        text = text.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        text += '\n\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
        gradle.write_text(text, encoding="utf-8")

