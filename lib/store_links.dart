String? publicSupportLink(String value) {
  final link = Uri.tryParse(value);
  if (link == null || link.scheme != 'https' || !link.hasAuthority ||
      link.host.isEmpty || link.userInfo.isNotEmpty) return null;
  final host = link.host.toLowerCase();
  if (host == 'github.com' || host.endsWith('.github.com') ||
      host == 'github.io' || host.endsWith('.github.io') ||
      host == 'githubusercontent.com' || host.endsWith('.githubusercontent.com')) {
    return null;
  }
  return link.toString();
}

final privacyPolicyUrl = publicSupportLink(const String.fromEnvironment('PRIVACY_POLICY_URL'));
final termsOfServiceUrl = publicSupportLink(const String.fromEnvironment('TERMS_OF_SERVICE_URL'));
final supportUrl = publicSupportLink(const String.fromEnvironment('SUPPORT_URL'));
