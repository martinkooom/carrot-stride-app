import 'dart:io';

void patch(String name, String marker, String replacement, String installed) {
  final file = File(name);
  final input = file.readAsStringSync();
  if (input.contains(installed)) return;
  if (!input.contains(marker)) throw StateError('Expected Flutter template marker in $name');
  file.writeAsStringSync(input.replaceFirst(marker, replacement));
}

void main() {
  const manifest = 'android/app/src/main/AndroidManifest.xml';
  patch(manifest, 'android:label="carrot_stride"', 'android:label="Carrot Stride"', 'android:label="Carrot Stride"');
  patch(manifest, '<application', '''
    <uses-permission android:name="android.permission.health.READ_STEPS" />
    <application''', 'android.permission.health.READ_STEPS');
  patch(manifest, '<application', '''
    <uses-permission android:name="android.permission.INTERNET" />
    <application''', 'android.permission.INTERNET');
  patch(manifest, '<queries>', '''
    <queries>
        <package android:name="com.google.android.apps.healthdata" />''', '<package android:name="com.google.android.apps.healthdata"');
  patch(manifest, '</application>', '''
        <activity android:name=".HealthPrivacyActivity" android:exported="true">
            <intent-filter>
                <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" />
            </intent-filter>
        </activity>
        <activity-alias android:name=".ViewPermissionUsageActivity"
            android:exported="true" android:targetActivity=".HealthPrivacyActivity"
            android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
            <intent-filter>
                <action android:name="android.intent.action.VIEW_PERMISSION_USAGE" />
                <category android:name="android.intent.category.HEALTH_PERMISSIONS" />
            </intent-filter>
        </activity-alias>
    </application>''', 'android:name=".ViewPermissionUsageActivity"');

  const source = 'android/app/src/main/kotlin/com/carrotstride/carrot_stride';
  patch('$source/MainActivity.kt', 'import io.flutter.embedding.android.FlutterActivity',
      'import io.flutter.embedding.android.FlutterFragmentActivity', 'import io.flutter.embedding.android.FlutterFragmentActivity');
  patch('$source/MainActivity.kt', ': FlutterActivity()', ': FlutterFragmentActivity()', ': FlutterFragmentActivity()');
  File('$source/HealthPrivacyActivity.kt').writeAsStringSync('''
package com.carrotstride.carrot_stride

import android.app.Activity
import android.os.Bundle
import android.widget.TextView

class HealthPrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "Health data privacy"
        val body = TextView(this)
        body.setPadding(48, 48, 48, 48)
        body.textSize = 18f
        body.text = "Carrot Stride reads step totals to grant XP and recruitment gates. " +
            "It stores totals and game progress locally and does not send them to a server. " +
            "You can revoke access in Health Connect and clear local data in Android app settings."
        setContentView(body)
    }
}
''');
  patch('android/app/build.gradle.kts', 'minSdk = flutter.minSdkVersion',
      'minSdk = 26', 'minSdk = 26');
  const plist = 'ios/Runner/Info.plist';
  if (!File(plist).existsSync()) return;
  patch(plist, '<dict>', '''
<dict>
	<key>NSHealthShareUsageDescription</key>
	<string>Carrot Stride reads your step totals to award walking XP and recruitment gates.</string>
	<key>NSHealthUpdateUsageDescription</key>
	<string>Carrot Stride only reads step totals.</string>''', 'NSHealthShareUsageDescription');
  final project = File('ios/Runner.xcodeproj/project.pbxproj');
  project.writeAsStringSync(project.readAsStringSync().replaceAll(
      RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = (12|13|14)\.0;'),
      'IPHONEOS_DEPLOYMENT_TARGET = 15.0;'));
  stdout.writeln('Native files configured. Add the HealthKit capability to Runner in Xcode.');
}
