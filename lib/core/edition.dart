// Which JARX this is. The MOM edition (the owner's mother) is built from the
// same code with --dart-define=JARX_EDITION=mom; every MOM-only change checks
// [kMomEdition], so the main app keeps behaving as it did.

const bool kMomEdition = String.fromEnvironment('JARX_EDITION') == 'mom';

/// Whether a release file belongs to this edition: MOM APKs carry "mom" in
/// their name (jarx_android_v2.4.8-mom+67_arm64-v8a.apk), so main-app
/// releases never update the MOM edition and MOM releases never reach
/// everyone else.
bool forThisEdition(String assetName, {bool mom = kMomEdition}) =>
    assetName.toLowerCase().contains('mom') == mom;
