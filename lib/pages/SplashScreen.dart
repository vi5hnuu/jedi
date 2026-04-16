import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/singletons/LoggerSingleton.dart';
import 'package:jedi/state/json-files-state/jsonFiles_bloc.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/StoragePermissions.dart';
import 'package:lottie/lottie.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;
  bool _adsInitialised = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final file = await _handleFileOpen();

    // Initialise ads (no child-directed — audience is developers)
    MobileAds.instance
        .updateRequestConfiguration(RequestConfiguration());

    MobileAds.instance.initialize().then((value) {
      if (!mounted) return;
      setState(() => _adsInitialised = true);
      LoggerSingleton().logger.i('Ads initialised');
      if (_timer == null || !_timer!.isActive) _goToDestination(file);
    });

    _timer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_adsInitialised) _goToDestination(file);
      _timer?.cancel();
    });

    BlocProvider.of<JsonFilesBloc>(context).add(const CreateMainDirs());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Constants.darkBg : Colors.white,
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // App name
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'JEDI',
              style: TextStyle(
                fontFamily: 'bangers',
                fontSize: 64,
                letterSpacing: 8,
                color: Constants.green400,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 32),
            child: Text(
              'JSON Editor & Viewer',
              style: TextStyle(
                fontFamily: 'oxanium',
                fontSize: 14,
                color: Constants.green400,
                letterSpacing: 2,
              ),
            ),
          ),
          SizedBox(
            width: 200,
            child: LottieBuilder.asset(
              'assets/lottie/document_loading.json',
              fit: BoxFit.fitWidth,
              animate: true,
              backgroundLoading: true,
            ),
          ),
          const SizedBox(height: 32),
          SpinKitPulse(color: Constants.green400),
        ],
      ),
    );
  }

  Future<void> _goToDestination(File? file) async {
    if (!mounted) return;
    if (file != null) {
      final granted = await StoragePermissions.isStoragePermissionGranted() ||
          await StoragePermissions.requestStoragePermissions();
      if (!mounted) return;
      if (granted) {
        GoRouter.of(context)
            .goNamed(AppRoutes.jsonViewer.name, extra: {'file': file});
      } else {
        GoRouter.of(context).goNamed(AppRoutes.filesRoute.name);
      }
    } else {
      GoRouter.of(context).goNamed(AppRoutes.filesRoute.name);
    }
  }

  Future<File?> _handleFileOpen() async {
    try {
      if (!Platform.isAndroid) return null;
      final intent = await const MethodChannel('app.channel.shared.data')
          .invokeMethod<String>('getSharedFile');
      if (intent != null) {
        return File(intent.startsWith('/root') ? intent.substring(5) : intent);
      }
    } catch (e) {
      LoggerSingleton().logger.e('handleFileOpen error: $e');
    }
    return null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
