import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/models/file-selection-config.dart';
import 'package:jedi/pages/ErrorPage.dart';
import 'package:jedi/pages/JsonEditor.dart';
import 'package:jedi/pages/JsonViewer.dart';
import 'package:jedi/pages/SearchScreen.dart';
import 'package:jedi/pages/SplashScreen.dart';
import 'package:jedi/pages/FilesScreen.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/singletons/NotificationService.dart';
import 'package:jedi/state/json-files-state/jsonFiles_bloc.dart';
import 'package:jedi/state/theme_cubit.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/StoragePermissions.dart';
import 'package:jedi/widgets/FilesListing.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const JediApp());
}

class JediApp extends StatelessWidget {
  const JediApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit()),
        BlocProvider(lazy: true, create: (_) => JsonFilesBloc()),
      ],
      child: BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (context, themeMode) {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => _applySystemUI(themeMode, context));
          return MaterialApp.router(
            scaffoldMessengerKey: NotificationService.messengerKey,
            title: 'JEDI',
            debugShowCheckedModeBanner: false,
            themeMode: themeMode,
            theme: _lightTheme(),
            darkTheme: _darkTheme(),
            routerConfig: _buildRouter(),
          );
        },
      ),
    );
  }

  void _applySystemUI(ThemeMode mode, BuildContext context) {
    final isDark = mode == ThemeMode.dark ||
        (mode == ThemeMode.system &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark);
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      systemNavigationBarColor: isDark ? Constants.darkBg : Constants.green100,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ));
  }

  ThemeData _lightTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Constants.green600,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: Constants.green100,
        canvasColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Constants.green400,
          foregroundColor: Constants.green100,
          titleTextStyle: TextStyle(
              color: Constants.green100,
              fontSize: 20,
              fontFamily: 'oxanium',
              fontWeight: FontWeight.w600),
          iconTheme: IconThemeData(color: Constants.green100),
          elevation: 4,
        ),
        textTheme: const TextTheme(
          bodySmall:  TextStyle(fontFamily: 'oxanium', color: Colors.black87),
          bodyMedium: TextStyle(fontFamily: 'oxanium', color: Colors.black87),
          bodyLarge:  TextStyle(fontFamily: 'oxanium', color: Colors.black87),
        ),
        cardColor: Colors.white.withOpacity(0.7),
        dividerColor: Constants.green300,
        inputDecorationTheme: const InputDecorationTheme(
          focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Constants.green600)),
          enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Constants.green400)),
        ),
      );

  ThemeData _darkTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Constants.darkGreen,
          brightness: Brightness.dark,
        ).copyWith(
          surface: Constants.darkSurface,
          onSurface: Constants.darkText,
        ),
        scaffoldBackgroundColor: Constants.darkBg,
        canvasColor: Constants.darkSurface,
        appBarTheme: const AppBarTheme(
          backgroundColor: Constants.darkAppBar,
          foregroundColor: Constants.darkText,
          titleTextStyle: TextStyle(
              color: Constants.darkText,
              fontSize: 20,
              fontFamily: 'oxanium',
              fontWeight: FontWeight.w600),
          iconTheme: IconThemeData(color: Constants.darkText),
          elevation: 4,
        ),
        textTheme: const TextTheme(
          bodySmall:  TextStyle(fontFamily: 'oxanium', color: Constants.darkText),
          bodyMedium: TextStyle(fontFamily: 'oxanium', color: Constants.darkText),
          bodyLarge:  TextStyle(fontFamily: 'oxanium', color: Constants.darkText),
        ),
        cardColor: Constants.darkCard,
        dividerColor: Constants.darkBorder,
        inputDecorationTheme: const InputDecorationTheme(
          focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Constants.darkGreen)),
          enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: Constants.darkBorder)),
        ),
        listTileTheme: const ListTileThemeData(
          tileColor: Constants.darkCard,
          textColor: Constants.darkText,
          iconColor: Constants.darkSubtext,
        ),
        popupMenuTheme: const PopupMenuThemeData(
          color: Constants.darkSurface,
          textStyle: TextStyle(color: Constants.darkText, fontFamily: 'oxanium'),
        ),
      );

  GoRouter _buildRouter() => GoRouter(
        debugLogDiagnostics: true,
        navigatorKey: _rootNavigatorKey,
        initialLocation: AppRoutes.splashRoute.path,
        redirect: (context, state) async {
          final granted = await StoragePermissions.isStoragePermissionGranted();
          if (granted) return null;
          return AppRoutes.errorRoute.path;
        },
        routes: [
          GoRoute(
            name: AppRoutes.splashRoute.name,
            path: AppRoutes.splashRoute.path,
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              child: const SplashScreen(),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            parentNavigatorKey: _rootNavigatorKey,
            name: AppRoutes.errorRoute.name,
            path: AppRoutes.errorRoute.path,
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              child: Errorpage(
                reason: state.extra is Map<String, Object>
                    ? ((state.extra as Map)['reason'] ??
                        ErrorReason.STORAGE_PERMISSION_DENIED)
                    : ErrorReason.STORAGE_PERMISSION_DENIED,
              ),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            parentNavigatorKey: _rootNavigatorKey,
            name: AppRoutes.jsonViewer.name,
            path: AppRoutes.jsonViewer.path,
            redirect: (context, state) async {
              if ((state.extra is! Map<String, Object>) ||
                  ((state.extra as Map<String, Object>)['file'] is! File)) {
                NotificationService.showSnackbar(
                    text: "No JSON file passed", color: Colors.red);
                return AppRoutes.errorRoute.path;
              } else if (!await ((state.extra as Map<String, Object>)['file']
                      as File)
                  .exists()) {
                NotificationService.showSnackbar(
                    text: "File does not exist", color: Colors.red);
                return AppRoutes.errorRoute.path;
              }
              return null;
            },
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              child: JsonViewer(
                  jsonFile: (state.extra as Map<String, Object>)['file'] as File),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            parentNavigatorKey: _rootNavigatorKey,
            name: AppRoutes.jsonEditor.name,
            path: AppRoutes.jsonEditor.path,
            redirect: (context, state) async {
              if ((state.extra is! Map<String, Object>) ||
                  ((state.extra as Map<String, Object>)['file'] is! File)) {
                NotificationService.showSnackbar(
                    text: "No JSON file passed", color: Colors.red);
                return AppRoutes.errorRoute.path;
              } else if (!await ((state.extra as Map<String, Object>)['file']
                      as File)
                  .exists()) {
                NotificationService.showSnackbar(
                    text: "File does not exist", color: Colors.red);
                return AppRoutes.errorRoute.path;
              }
              return null;
            },
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              child: JsonEditor(
                  jsonFile: (state.extra as Map<String, Object>)['file'] as File),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            parentNavigatorKey: _rootNavigatorKey,
            name: AppRoutes.searchRoute.name,
            path: AppRoutes.searchRoute.path,
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              child: SearchScreen(),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) =>
                      FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            path: AppRoutes.filesRoute.path,
            name: AppRoutes.filesRoute.name,
            builder: (context, state) => const FilesScreen(),
            routes: [
              GoRoute(
                path: AppRoutes.filesListingRoute.path,
                name: AppRoutes.filesListingRoute.name,
                pageBuilder: (context, state) {
                  final config = state.extra as FileSelectionConfig;
                  return CustomTransitionPage<void>(
                    key: state.pageKey,
                    child: FilesListing(config: config),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) =>
                            FadeTransition(opacity: animation, child: child),
                  );
                },
              ),
            ],
          ),
        ],
      );
}
