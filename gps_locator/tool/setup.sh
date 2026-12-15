#!/usr/bin/env bash
# បង្កើត folder android/ ios/ ហើយបន្ថែមសិទ្ធិ GPS និង Internet
set -e
cd "$(dirname "$0")/.."

flutter create --org com.example --project-name gps_locator --platforms android,ios .

MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q ACCESS_FINE_LOCATION "$MANIFEST"; then
  sed -i.bak 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\
    <application#' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi
# ប្តូរឈ្មោះកម្មវិធីដែលបង្ហាញលើទូរស័ព្ទ
sed -i.bak 's#android:label="[^"]*"#android:label="GPS Locator"#' "$MANIFEST" && rm -f "$MANIFEST.bak"

PLIST=ios/Runner/Info.plist
if [ -f "$PLIST" ] && ! grep -q NSLocationWhenInUseUsageDescription "$PLIST"; then
  perl -0pi -e 's#</dict>\s*</plist>#\t<key>NSLocationWhenInUseUsageDescription</key>\n\t<string>កម្មវិធីត្រូវការទីតាំង GPS ដើម្បីបង្ហាញលើផែនទី</string>\n\t<key>NSCameraUsageDescription</key>\n\t<string>កម្មវិធីនេះត្រូវការប្រើប្រាស់កាមេរ៉ា ដើម្បីថតរូបភាពភ្ជាប់ជាមួយចំណុចទីតាំង GPS។</string>\n\t<key>NSPhotoLibraryUsageDescription</key>\n\t<string>កម្មវិធីត្រូវការចូលប្រើរូបភាព ដើម្បីភ្ជាប់ជាមួយចំណុចទីតាំង។</string>\n</dict>\n</plist>#' "$PLIST"
fi

flutter pub get
echo "✅ រួចរាល់! ឥឡូវអាចរត់ flutter run ឬ flutter build apk --release"
