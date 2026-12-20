/// Data shapes returned by the IMAXX user API.
library;

class User {
  const User({
    required this.id,
    this.email,
    this.phone,
    this.name,
    this.avatarUrl,
    this.language = 'en',
    this.notificationPrefs = const {},
    this.status = 'active',
    this.emailVerified = false,
    this.phoneVerified = false,
    this.hasPassword = false,
    this.hasParentalPin = false,
    this.googleLinked = false,
    this.deletionRequestedAt,
  });

  final String id;
  final String? email, phone, name, avatarUrl;
  final String language, status;
  final Map<String, bool> notificationPrefs;
  final bool emailVerified, phoneVerified, hasPassword, hasParentalPin, googleLinked;
  final DateTime? deletionRequestedAt;

  /// Email, else phone: what the account screens show as "signed in as".
  String get handle => email ?? phone ?? '';

  factory User.fromJson(Map<String, dynamic> j) => User(
    id: j['id'] as String,
    email: j['email'] as String?,
    phone: j['phone'] as String?,
    name: j['name'] as String?,
    avatarUrl: j['avatarUrl'] as String?,
    language: (j['language'] as String?) ?? 'en',
    notificationPrefs: {
      for (final e in ((j['notificationPrefs'] as Map?) ?? const {}).entries) '${e.key}': e.value == true,
    },
    status: (j['status'] as String?) ?? 'active',
    emailVerified: j['emailVerified'] == true,
    phoneVerified: j['phoneVerified'] == true,
    hasPassword: j['hasPassword'] == true,
    hasParentalPin: j['hasParentalPin'] == true,
    googleLinked: j['googleLinked'] == true,
    deletionRequestedAt: DateTime.tryParse('${j['deletionRequestedAt']}'),
  );
}

/// Age ratings, lowest → highest.
enum AgeRating {
  u('U', 'U', 'All ages'),
  ua7('UA7', 'U/A 7+', 'Ages 7 and up'),
  ua13('UA13', 'U/A 13+', 'Ages 13 and up'),
  ua16('UA16', 'U/A 16+', 'Ages 16 and up'),
  a('A', 'A', 'Adults 18+');

  const AgeRating(this.code, this.label, this.description);
  final String code, label, description;

  static AgeRating parse(String? code) => values.firstWhere((r) => r.code == code, orElse: () => AgeRating.a);

  /// Kids profiles can't go above U/A 13+.
  static const kidsMax = AgeRating.ua13;
}

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.avatar,
    this.isKids = false,
    this.maxAgeRating = AgeRating.a,
    this.language = 'en',
    this.isPrimary = false,
    this.isLocked = false,
    this.requiresPin = false,
  });

  final String id, name, avatar, language;
  final bool isKids, isPrimary, isLocked, requiresPin;
  final AgeRating maxAgeRating;

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    avatar: (j['avatar'] as String?) ?? 'avatar_01',
    isKids: j['isKids'] == true,
    maxAgeRating: AgeRating.parse(j['maxAgeRating'] as String?),
    language: (j['language'] as String?) ?? 'en',
    isPrimary: j['isPrimary'] == true,
    isLocked: j['isLocked'] == true,
    requiresPin: j['requiresPin'] == true,
  );
}

class ProfilesState {
  const ProfilesState({this.accountHasPin = false, this.maxProfiles = 5, this.profiles = const []});
  final bool accountHasPin;
  final int maxProfiles;
  final List<Profile> profiles;

  bool get canAdd => profiles.length < maxProfiles;

  factory ProfilesState.fromJson(Map<String, dynamic> j) => ProfilesState(
    accountHasPin: j['accountHasPin'] == true,
    maxProfiles: (j['maxProfiles'] as num?)?.toInt() ?? 5,
    profiles: [for (final p in (j['profiles'] as List? ?? const [])) Profile.fromJson(p as Map<String, dynamic>)],
  );
}

class Device {
  const Device({
    required this.id,
    required this.platform,
    this.deviceName,
    this.appVersion,
    this.lastSeenAt,
    this.loggedInAt,
    this.isCurrent = false,
  });

  final String id, platform;
  final String? deviceName, appVersion;
  final DateTime? lastSeenAt, loggedInAt;
  final bool isCurrent;

  factory Device.fromJson(Map<String, dynamic> j) => Device(
    id: j['id'] as String,
    platform: (j['platform'] as String?) ?? 'android',
    deviceName: j['deviceName'] as String?,
    appVersion: j['appVersion'] as String?,
    lastSeenAt: DateTime.tryParse('${j['lastSeenAt']}'),
    loggedInAt: DateTime.tryParse('${j['loggedInAt']}'),
    isCurrent: j['isCurrent'] == true,
  );
}

/// Languages offered for profiles and the account.
const appLanguages = {
  'en': 'English',
  'hi': 'हिन्दी',
  'mr': 'मराठी',
  'ta': 'தமிழ்',
  'te': 'తెలుగు',
  'bn': 'বাংলা',
  'kn': 'ಕನ್ನಡ',
  'ml': 'മലയാളം',
  'gu': 'ગુજરાતી',
};

/// `POST /auth/device/code`: what the TV shows while it waits for the phone.
class DeviceCode {
  const DeviceCode({
    required this.deviceCode,
    required this.userCode,
    this.verificationUrl,
    this.verificationUrlComplete,
    this.expiresIn = 600,
    this.interval = 5,
  });

  final String deviceCode, userCode;
  final String? verificationUrl, verificationUrlComplete;
  final int expiresIn, interval;

  /// The activate page, or null while the backend still points it at localhost.
  String? get publicUrl => _public(verificationUrl);

  /// What the QR code holds: the activate page with the code filled in. Null like [publicUrl].
  String? get qrUrl => _public(verificationUrlComplete) ?? publicUrl;

  static String? _public(String? url) {
    final host = Uri.tryParse(url ?? '')?.host ?? '';
    return host.isEmpty || host == 'localhost' || host == '127.0.0.1' ? null : url;
  }

  factory DeviceCode.fromJson(Map<String, dynamic> j) => DeviceCode(
    deviceCode: j['deviceCode'] as String,
    userCode: j['userCode'] as String,
    verificationUrl: j['verificationUrl'] as String?,
    verificationUrlComplete: j['verificationUrlComplete'] as String?,
    expiresIn: (j['expiresIn'] as num?)?.toInt() ?? 600,
    interval: (j['interval'] as num?)?.toInt() ?? 5,
  );
}

enum DeviceCodeStatus { pending, approved, expired }
