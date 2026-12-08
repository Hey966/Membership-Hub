/// Distribution profile for the Google Play and App Store build.
bool get storeBuild => true;

bool get storeTestBuild => false;

/// The cloud backup stays hidden in store builds until it is tested on a
/// device and the privacy policy, terms and Data safety are updated.
bool get cloudBackupReleased => false;

/// Play internal testing builds (Build store releases with "internal testing
/// only") show cloud backup so it can be tried on a real phone before release.
/// Those bundles are for the internal track only; review and production
/// builds leave this false.
bool get cloudBackupPreview => const bool.fromEnvironment('CLOUD_BACKUP_PREVIEW');
