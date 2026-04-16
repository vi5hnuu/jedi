import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/models/file-selection-config.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/state/theme_cubit.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/widgets/BannerAdd.dart';
import 'package:jedi/widgets/DirectoryFilesListing.dart';

class FilesListing extends StatelessWidget {
  final FileSelectionConfig config;

  const FilesListing({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 5,
        leading: const Padding(
          padding: EdgeInsets.only(left: 12),
          child: Center(
            child: Text(
              'JEDI',
              style: TextStyle(
                color: Constants.green100,
                fontFamily: 'bangers',
                letterSpacing: 3,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
              softWrap: false,
              overflow: TextOverflow.visible,
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            tooltip: isDark ? 'Light mode' : 'Dark mode',
            onPressed: () => context.read<ThemeCubit>().toggle(context),
          ),
          IconButton(
            onPressed: () => GoRouter.of(context).pushNamed(AppRoutes.searchRoute.name),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: DirectoryFilesListing(
              onFileClick: config.onFileClick,
              excludeShowingDirsPath: config.excludeShowingDirsPath,
              directoryPath: config.path,
            ),
          ),
          const BannerAdd(),
        ],
      ),
    );
  }
}
