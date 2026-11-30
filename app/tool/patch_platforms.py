#!/usr/bin/env python3
"""`flutter create .` ile üretilen platform dosyalarına gerekli izinleri ekler.

Kullanım (app/ klasöründe):  python3 tool/patch_platforms.py
Birden fazla çalıştırmak güvenlidir; izinler zaten varsa tekrar eklenmez.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

ANDROID_PERMS = """
    <!-- arac-teshis izinleri -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <!-- USB kablolu OBD adaptörü (OTG); USB'siz telefonlarda da kurulabilsin -->
    <uses-feature android:name="android.hardware.usb.host" android:required="false" />
    <queries>
        <intent><action android:name="android.intent.action.DIAL" /></intent>
        <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
    </queries>
"""

IOS_KEYS = """
	<!-- arac-teshis izinleri -->
	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Araç teşhis adaptörüne bağlanmak için Bluetooth gerekir.</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>Size en yakın servisleri göstermek için konumunuz kullanılır.</string>
	<key>NSLocalNetworkUsageDescription</key>
	<string>Wi-Fi OBD adaptörüne bağlanmak için yerel ağ erişimi gerekir.</string>
	<key>NSCameraUsageDescription</key>
	<string>Gösterge panelindeki uyarı lambalarını tanımak için kamera kullanılır.</string>
	<key>NSPhotoLibraryUsageDescription</key>
	<string>Gösterge paneli fotoğrafını galeriden seçebilmeniz için.</string>
	<key>LSApplicationQueriesSchemes</key>
	<array><string>tel</string><string>https</string><string>whatsapp</string></array>
"""

MARKER = "arac-teshis izinleri"


def patch_android():
    f = ROOT / "android/app/src/main/AndroidManifest.xml"
    if not f.exists():
        print("Android klasörü yok, atlandı")
        return
    s = f.read_text(encoding="utf-8")
    if MARKER in s:
        print("Android: zaten ekli")
        return
    s = s.replace("<application", ANDROID_PERMS.lstrip("\n") + "    <application", 1)
    f.write_text(s, encoding="utf-8")
    print("Android: izinler eklendi")


AUTH_ACTIVITY = """
        <!-- Google ile giriş: tarayıcıdan gostergem://auth adresiyle uygulamaya dönüş -->
        <activity android:name="com.linusu.flutter_web_auth_2.CallbackActivity" android:exported="true">
            <intent-filter android:label="flutter_web_auth_2">
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="gostergem" />
            </intent-filter>
        </activity>
"""


def patch_android_auth():
    f = ROOT / "android/app/src/main/AndroidManifest.xml"
    if not f.exists():
        return
    s = f.read_text(encoding="utf-8")
    if "flutter_web_auth_2.CallbackActivity" in s:
        return
    s = s.replace("</application>", AUTH_ACTIVITY.lstrip("\n") + "    </application>", 1)
    f.write_text(s, encoding="utf-8")
    print("Android: giriş dönüş adresi eklendi")


def patch_android_lint():
    # Bazı eklentilerin (image_picker_android) yayın derlemesindeki lint denetimi,
    # yeni Android lint sürümleriyle çöküyor. Bu denetim uygulamanın çalışmasını etkilemez.
    lint_fix = (
        "\n// arac-teshis: eklentilerdeki lintVital görevleri kapalı\n"
        "subprojects {\n"
        "    tasks.matching { it.name.startsWith(\"lintVital\") }.configureEach { enabled = false }\n"
        "}\n"
    )
    for g in [ROOT / "android/build.gradle.kts", ROOT / "android/build.gradle"]:
        if g.exists():
            t = g.read_text(encoding="utf-8")
            if "lintVital" not in t:
                g.write_text(t + lint_fix, encoding="utf-8")
                print(f"Android: {g.name} lint düzeltmesi eklendi")
            break


def patch_ios():
    f = ROOT / "ios/Runner/Info.plist"
    if not f.exists():
        print("iOS klasörü yok, atlandı")
        return
    s = f.read_text(encoding="utf-8")
    if MARKER not in s:
        s = s.replace("<dict>", "<dict>" + IOS_KEYS.rstrip(), 1)
        f.write_text(s, encoding="utf-8")
        print("iOS: izinler eklendi")
    else:
        print("iOS: zaten ekli")

    podfile = ROOT / "ios/Podfile"
    if podfile.exists():
        p = podfile.read_text(encoding="utf-8")
        p = re.sub(r"^#?\s*platform :ios, '[\d.]+'", "platform :ios, '13.0'", p, count=1, flags=re.M)
        podfile.write_text(p, encoding="utf-8")


APP_NAME = "Göstergem"


def patch_app_name():
    """Telefonda ve tarayıcıda görünen uygulama adı: proje adı (arac_teshis) yerine Göstergem."""
    m = ROOT / "android/app/src/main/AndroidManifest.xml"
    if m.exists():
        s = m.read_text(encoding="utf-8")
        s2 = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', s, count=1)
        if s2 != s:
            m.write_text(s2, encoding="utf-8")
            print("Android: uygulama adı Göstergem")
    plist = ROOT / "ios/Runner/Info.plist"
    if plist.exists():
        s = plist.read_text(encoding="utf-8")
        s2 = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", rf"\g<1>{APP_NAME}\g<2>", s, count=1)
        s2 = re.sub(r"(<key>CFBundleName</key>\s*<string>)[^<]*(</string>)", rf"\g<1>{APP_NAME}\g<2>", s2, count=1)
        if s2 != s:
            plist.write_text(s2, encoding="utf-8")
            print("iOS: uygulama adı Göstergem")
    index = ROOT / "web/index.html"
    if index.exists():
        s = index.read_text(encoding="utf-8")
        s2 = re.sub(r"<title>[^<]*</title>", f"<title>{APP_NAME}</title>", s, count=1)
        s2 = re.sub(r'(name="apple-mobile-web-app-title" content=")[^"]*"', rf'\g<1>{APP_NAME}"', s2, count=1)
        if s2 != s:
            index.write_text(s2, encoding="utf-8")
            print("Web: sayfa başlığı Göstergem")
    manifest = ROOT / "web/manifest.json"
    if manifest.exists():
        s = manifest.read_text(encoding="utf-8")
        s2 = re.sub(r'"(short_name|name)":\s*"[^"]*"', rf'"\1": "{APP_NAME}"', s)
        if s2 != s:
            manifest.write_text(s2, encoding="utf-8")
            print("Web: manifest adı Göstergem")


def patch_web_cookie_banner():
    """Web uygulamasına çerez bildirimini ekler (backend'in /cerez.js dosyası).
    API_BASE_URL ortam değişkeni yoksa (yerel derleme) atlanır."""
    import os
    api = os.environ.get("API_BASE_URL", "").strip().rstrip("/")
    index = ROOT / "web/index.html"
    if not api or not index.exists():
        print("Web: çerez bildirimi atlandı (API_BASE_URL yok)")
        return
    s = index.read_text(encoding="utf-8")
    if "/cerez.js" in s:
        return
    s = s.replace("</body>", f'  <script src="{api}/cerez.js" defer></script>\n</body>', 1)
    index.write_text(s, encoding="utf-8")
    print("Web: çerez bildirimi eklendi")


if __name__ == "__main__":
    patch_app_name()
    patch_web_cookie_banner()
    patch_android()
    patch_android_auth()
    patch_android_lint()
    patch_ios()
    sys.exit(0)
