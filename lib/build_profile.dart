/// Distribution profile for the Google Play and App Store build.
bool get storeBuild => true;

bool get storeTestBuild => false;

/// The cloud backup stays hidden in store builds until it is tested on a
/// device and the privacy policy, terms and Data safety are updated.
bool get cloudBackupReleased => false;
