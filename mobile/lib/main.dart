import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:peerup/features/tongue/data/tongue_twister_repository.dart';

import 'app.dart';
import 'core/auth/auth_repository.dart';
import 'core/auth/auth_service.dart';
import 'core/auth/token_manager.dart';
import 'core/call/call_repository.dart';
import 'core/call/call_service.dart';
import 'core/call/webrtc_service.dart';
import 'core/live/live_presence_repository.dart';
import 'core/live/live_presence_service.dart';
import 'core/matchmaking/matchmaking_repository.dart';
import 'core/matchmaking/matchmaking_service.dart';
import 'core/network/api_client.dart';
import 'core/realtime/realtime_socket_service.dart';
import 'core/router/app_router.dart';
import 'core/storage/token_storage.dart';
import 'core/theme/theme_cubit.dart';
import 'features/ai/ai_repository.dart';
import 'features/ai/bloc/ai_catalog_cubit.dart';
import 'features/ai/bloc/ai_session_cubit.dart';
import 'features/auth/bloc/auth_cubit.dart';
import 'features/call/cubit/call_cubit.dart';
import 'features/chat/chat_repository.dart';
import 'features/friends/bloc/friends_cubit.dart';
import 'features/friends/friends_repository.dart';
import 'features/live/cubit/live_cubit.dart';
import 'features/matchmaking/cubit/matchmaking_cubit.dart';
import 'features/notifications/bloc/notifications_cubit.dart';
import 'features/notifications/notifications_repository.dart';
import 'features/premium/bloc/premium_cubit.dart';
import 'features/premium/subscription_repository.dart';
import 'features/profile/bloc/profile_cubit.dart';
import 'features/profile/profile_repository.dart';
import 'features/tongue/bloc/tongue_twister_bloc.dart';
import 'features/tongue/bloc/tongue_twister_event.dart';
import 'features/tongue/bloc/tongue_twister_state.dart';
import 'core/subscription/premium_access_guard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final tokens = TokenStorage();
  final tokenManager = TokenManager(storage: tokens);

  // Create the API client first; the Premium-required callback is wired up
  // after the PremiumAccessGuard and router exist (below) to avoid a circular
  // dependency: apiClient → onPremiumRequired → premiumAccessGuard →
  // subscriptionRepository → apiClient.
  final apiClient = ApiClient(tokens: tokenManager);

  final authRepository = AuthRepository(apiClient);
  final authService = AuthService(repo: authRepository, tokens: tokenManager);
  final authCubit = AuthCubit(auth: authService);
  final router = AppRouter(authCubit: authCubit).router;

  final subscriptionRepository = SubscriptionRepository(apiClient);
  final premiumAccessGuard = PremiumAccessGuard(
    subscriptionRepository: subscriptionRepository,
    pushToPremium: (String path, {Object? extra}) => router.push(path, extra: extra),
  );

  // Wire the centralized PREMIUM_REQUIRED handler now that the guard exists.
  apiClient.onPremiumRequired = () => premiumAccessGuard.navigateToPremium();

  final realtime = RealtimeSocketService(tokens: tokenManager);
  final webRtc = WebRtcService();

  final profileRepository = ProfileRepository(apiClient);
  final aiRepository = AIRepository(apiClient);
  final livePresenceRepository = LivePresenceRepository(apiClient);
  final livePresenceService = LivePresenceService(
    socket: realtime,
    repo: livePresenceRepository,
  );
  final matchmakingRepository = MatchmakingRepository(apiClient);
  final matchmakingService = MatchmakingService(
    socket: realtime,
    repo: matchmakingRepository,
    live: livePresenceService,
  );
  final callRepository = CallRepository(apiClient);
  final callService = CallService(
    socket: realtime,
    repo: callRepository,
    webRtc: webRtc,
  );
  final notificationsRepository = NotificationsRepository(apiClient);
  final friendsRepository = FriendsRepository(apiClient);
  final chatRepository = ChatRepository(apiClient);

  final themeCubit = ThemeCubit();
  final liveCubit = LiveCubit(service: livePresenceService);
  final matchmakingCubit = MatchmakingCubit(service: matchmakingService);
  final callCubit = CallCubit(call: callService);
  final tongueTwisterRepository = TongueTwisterRepository(apiClient);

  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ApiClient>.value(value: apiClient),
        RepositoryProvider<TokenStorage>.value(value: tokens),
        RepositoryProvider<TokenManager>.value(value: tokenManager),
        RepositoryProvider<RealtimeSocketService>.value(value: realtime),
        RepositoryProvider<WebRtcService>.value(value: webRtc),
        RepositoryProvider<AuthRepository>.value(value: authRepository),
        RepositoryProvider<AuthService>.value(value: authService),
        RepositoryProvider<ProfileRepository>.value(value: profileRepository),
        RepositoryProvider<AIRepository>.value(value: aiRepository),
        RepositoryProvider<LivePresenceRepository>.value(
          value: livePresenceRepository,
        ),
        RepositoryProvider<TongueTwisterRepository>.value(
          value: tongueTwisterRepository,
        ),
        RepositoryProvider<LivePresenceService>.value(
          value: livePresenceService,
        ),
        RepositoryProvider<MatchmakingRepository>.value(
          value: matchmakingRepository,
        ),
        RepositoryProvider<MatchmakingService>.value(value: matchmakingService),
        RepositoryProvider<CallRepository>.value(value: callRepository),
        RepositoryProvider<CallService>.value(value: callService),
        RepositoryProvider<NotificationsRepository>.value(
          value: notificationsRepository,
        ),
        RepositoryProvider<FriendsRepository>.value(value: friendsRepository),
        RepositoryProvider<ChatRepository>.value(value: chatRepository),
        RepositoryProvider<SubscriptionRepository>.value(
          value: subscriptionRepository,
        ),
        RepositoryProvider<PremiumAccessGuard>.value(value: premiumAccessGuard),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: authCubit),
          BlocProvider.value(value: themeCubit),
          BlocProvider(
            create: (_) => ProfileCubit(profileRepository: profileRepository),
          ),
          BlocProvider<LiveCubit>.value(value: liveCubit),
          BlocProvider<MatchmakingCubit>.value(value: matchmakingCubit),
          BlocProvider<CallCubit>.value(value: callCubit),
          BlocProvider(create: (_) => AISessionCubit(repo: aiRepository)),
          BlocProvider(create: (_) => AICatalogCubit(repo: aiRepository)),
          BlocProvider(
            create:
                (_) => NotificationsCubit(
                  repo: notificationsRepository,
                  socket: realtime,
                ),
          ),
          BlocProvider(
            create:
                (_) => FriendsCubit(
                  repo: friendsRepository,
                  socket: realtime,
                  currentUserId: () => authCubit.state.user?.id,
                ),
          ),
          BlocProvider(
            create: (_) => PremiumCubit(repo: subscriptionRepository),
          ),
          BlocProvider<TongueTwisterBloc>(
            create:
                (context) =>
                    TongueTwisterBloc(context.read<TongueTwisterRepository>())
                      ..add(FetchTongueTwisters()),
          ),
        ],
        child: PeerUpApp(
          router: router,
          authCubit: authCubit,
          themeCubit: themeCubit,
        ),
      ),
    ),
  );
}
