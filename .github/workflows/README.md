# GPS Locator & Map (OpenStreetMap)

Developed by CHUM SAMPHEA

កម្មវិធីទូរស័ព្ទ Flutter សម្រាប់ស្ទង់ទីតាំង GPS៖

- ចាប់យកទីតាំង WGS84 និងបំប្លែងជា UTM Zone 48N
- ផែនទី OpenStreetMap / Satellite (Esri)
- រក្សាទុកចំណុច ជាមួយឈ្មោះ កំណត់ចំណាំ និងរូបថត (មិនបាត់ពេលបិទកម្មវិធី)
- ខ្សែភ្ជាប់ចំណុច និងគណនាប្រវែង
- Real-time Tracking (កត់ត្រាផ្លូវរៀងរាល់ ៣ ម៉ែត្រ)
- Export ជា CSV, KML ឬ ZIP (CSV + KML + រូបថត)

## វិធីទី ១ — Build APK ដោយមិនចាំបាច់ដំឡើង Flutter (GitHub Actions)

1. បង្កើត repository ថ្មីនៅលើ GitHub
2. Upload ឯកសារទាំងអស់ក្នុង folder នេះ (រួមទាំង folder `.github`)
3. ចូលទៅ tab **Actions** → រង់ចាំ workflow "Build Android APK" (~៥-៨ នាទី)
4. ចុចលើ run ដែលបានជោគជ័យ → ទាញយក **gps-locator-apk** នៅផ្នែក Artifacts
5. ពន្លា zip → ផ្ទេរ `app-release.apk` ទៅទូរស័ព្ទ ហើយដំឡើង
   (អនុញ្ញាត "Install unknown apps" ប្រសិនបើទូរស័ព្ទសួរ)

## វិធីទី ២ — Build លើកុំព្យូទ័រផ្ទាល់ខ្លួន

ត្រូវមាន Flutter SDK និង Android Studio (`flutter doctor` ត្រូវតែមិនមានកំហុស)

```bash
bash tool/setup.sh          # បង្កើត android/ ios/ និងបន្ថែមសិទ្ធិ GPS
flutter run                 # សាកល្បងលើទូរស័ព្ទដែលភ្ជាប់ USB
flutter build apk --release # បង្កើត APK
```

APK នឹងនៅ៖ `build/app/outputs/flutter-apk/app-release.apk`

នៅលើ Windows (គ្មាន bash) អាចរត់ `flutter create --org com.example --project-name gps_locator .`
រួចបន្ថែមបន្ទាត់ខាងក្រោមក្នុង `android/app/src/main/AndroidManifest.xml` មុន `<application`៖

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
```

## កំណត់សម្គាល់

- ចំណុចដែលរក្សាទុក ត្រូវបានរក្សាក្នុងទូរស័ព្ទ ប៉ុន្តែបើលុបកម្មវិធីចោល ទិន្នន័យនឹងបាត់ — សូម Export ទុកជាប្រចាំ
- Tracking ដំណើរការតែពេលកម្មវិធីបើកនៅលើអេក្រង់ប៉ុណ្ណោះ
- APK នេះ sign ដោយ debug key — ល្អសម្រាប់ប្រើផ្ទៃក្នុង មិនទាន់សម្រាប់ Google Play
- ផែនទី OpenStreetMap ត្រូវការ Internet
