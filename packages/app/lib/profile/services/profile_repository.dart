/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';
import 'dart:io';

import 'package:hollybike/association/club_appearance_cache.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/services/profile_api.dart';
import 'package:hollybike/profile/types/profile_identifier.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:rxdart/rxdart.dart';

import '../types/profile.dart';

class ProfileRepository {
  final AuthPersistence authPersistence;
  final Map<SessionKey, Profile> profiles;
  final Map<SessionKey, List<MinimalUser>> users;
  final ProfileApi profileApi;
  final ClubAppearanceCache? appearance;

  final Subject<ProfileIdentifier> _profileInvalidationStream =
      BehaviorSubject();

  Stream<ProfileIdentifier> get profileInvalidationStream =>
      _profileInvalidationStream.stream;

  void invalidateCurrentProfile() async {
    final currentSession = await authPersistence.currentSession;
    if (currentSession == null) return;

    final profile = profiles[currentSession.key];
    profiles.remove(currentSession.key);

    if (profile is Profile && users.containsKey(currentSession.key)) {
      users[currentSession.key] = users[currentSession.key]!
          .where((user) => user.id != profile.id)
          .toList();
    }

    _profileInvalidationStream.add(
      ProfileIdentifier(session: currentSession, id: profile?.id),
    );
  }

  ProfileRepository({
    required this.authPersistence,
    required this.profileApi,
    this.appearance,
  }) : profiles = {},
       users = {};

  FutureOr<Profile> getProfile(
    AuthSession session, {
    bool isForce = false,
  }) async {
    if (!isForce) {
      final cachedProfile = profiles[session.key];
      if (cachedProfile is Profile) return cachedProfile;
    }

    final profile = await profileApi.getProfile(session);

    unawaited(appearance?.save(session.key, profile.association));
    profiles[session.key] = profile;
    return profile;
  }

  FutureOr<MinimalUser> getUserById(
    int id,
    AuthSession currentSession, {
    bool isForce = false,
  }) async {
    final key = currentSession.key;
    if (!isForce) {
      final profile = profiles[key];
      if (profile?.id == id) return profile!.toMinimalUser();
      final cached = users[key]?.where((user) => user.id == id).firstOrNull;
      if (cached != null) return cached;
    }
    final user = await profileApi.getUserById(id, currentSession);
    users[key] = [...?users[key]?.where((old) => old.id != id), user];
    return user;
  }

  Future<PaginatedList<MinimalUser>> searchProfiles(
    int? page,
    int eventsPerPage,
    String query,
  ) async {
    return profileApi.searchUsers(page ?? 0, eventsPerPage, query);
  }

  Future<Profile> updateMyProfile(
    String username,
    String? description,
    File? image,
  ) async {
    final updatedProfile = await profileApi.updateProfile(
      username,
      description,
      image,
    );

    return updatedProfile;
  }

  Future<void> updateMyPassword(String oldPassword, String newPassword) {
    return profileApi.updatePassword(oldPassword, newPassword);
  }

  Future<void> resetPassword(String email, {String? host}) {
    return profileApi.resetPassword(email, host: host);
  }
}
