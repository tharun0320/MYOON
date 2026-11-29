import '../../../../features/auth/domain/models/auth_user.dart';

/// Domain model for an authenticated MYOON customer profile.
///
/// Encapsulates editable profile attributes (`displayName`) backed by
/// `public.profiles`, combined with verified contact details (`email`,
/// `phoneNumber`, `photoUrl`) from Supabase Auth. User identity (`id`) is immutable.
class CustomerProfile {
  final String id;
  final String? displayName;
  final String? email;
  final String? phoneNumber;
  final String? photoUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CustomerProfile({
    required this.id,
    this.displayName,
    this.email,
    this.phoneNumber,
    this.photoUrl,
    this.createdAt,
    this.updatedAt,
  });

  /// Creates a [CustomerProfile] initialized from an [AuthUser].
  factory CustomerProfile.fromAuthUser(AuthUser user) => CustomerProfile(
    id: user.id,
    displayName: user.displayName,
    email: user.email,
    phoneNumber: user.phoneNumber,
    photoUrl: user.photoUrl,
  );

  /// Converts this profile to an [AuthUser] projection.
  AuthUser toAuthUser() => AuthUser(
    id: id,
    displayName: displayName,
    email: email,
    phoneNumber: phoneNumber,
    photoUrl: photoUrl,
  );

  CustomerProfile copyWith({
    String? id,
    String? displayName,
    String? email,
    String? phoneNumber,
    String? photoUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => CustomerProfile(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    email: email ?? this.email,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    photoUrl: photoUrl ?? this.photoUrl,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerProfile &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          displayName == other.displayName &&
          email == other.email &&
          phoneNumber == other.phoneNumber &&
          photoUrl == other.photoUrl &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    email,
    phoneNumber,
    photoUrl,
    createdAt,
    updatedAt,
  );

  @override
  String toString() =>
      'CustomerProfile(id: $id, displayName: $displayName, email: $email, phoneNumber: $phoneNumber)';
}
