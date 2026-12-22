// Which JARX this is. The MOM edition (the owner's mother) is built from the
// same code with --dart-define=JARX_EDITION=mom; every MOM-only change checks
// [kMomEdition], so the main app keeps behaving as it did.

const bool kMomEdition = String.fromEnvironment('JARX_EDITION') == 'mom';

/// Whether a release file is a MOM APK: `jarx_mom_v2.4.8+67_arm64-v8a.apk`.
/// The name must NOT contain "android": phones on 2.4.7+66 and older take
/// any release file with "android" in its name as their update, so a MOM
/// file named that way would be offered to everyone.
bool isMomApk(String assetName) {
  final n = assetName.toLowerCase().split('/').last;
  return n.startsWith('jarx_mom_') && n.endsWith('.apk');
}
