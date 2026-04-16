import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/models/file-selection-config.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/services/recent_files_service.dart';
import 'package:jedi/state/theme_cubit.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/utility.dart';
import 'package:jedi/widgets/BannerAdd.dart';
import 'package:jedi/widgets/StorageTile.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  late final GoRouter _router = GoRouter.of(context);
  List<File> _recentFiles = [];
  bool _recentLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final files = await RecentFilesService().getAll();
    if (mounted) setState(() { _recentFiles = files; _recentLoaded = true; });
  }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? Constants.darkGreen : Constants.green600;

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
          // ── Theme toggle ──────────────────────────────────────────────
          IconButton(
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            tooltip: isDark ? 'Light mode' : 'Dark mode',
            onPressed: () => context.read<ThemeCubit>().toggle(context),
          ),
          // ── Search ────────────────────────────────────────────────────
          IconButton(
            onPressed: () => _router.pushNamed(AppRoutes.searchRoute.name),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  // ── Recent files ───────────────────────────────────────
                  if (_recentLoaded && _recentFiles.isNotEmpty)
                    _RecentFilesSection(
                      files: _recentFiles,
                      onFileClick: _onFileClick,
                      onClearAll: () async {
                        await RecentFilesService().clear();
                        _loadRecent();
                      },
                      onRemove: (f) async {
                        await RecentFilesService().remove(f);
                        _loadRecent();
                      },
                    ),
                  if (!_recentLoaded)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                          child: SpinKitThreeBounce(
                              color: Constants.green400, size: 14)),
                    ),

                  // ── Storage locations ──────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.only(left: 16, top: 20, bottom: 8),
                    child: Text(
                      'Storage',
                      style: TextStyle(
                        color: accent,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StorageTile(
                    onTap: () => _router.pushNamed(
                      AppRoutes.filesListingRoute.name,
                      extra: FileSelectionConfig(
                          onFileClick: _onFileClick,
                          limitToExtensions: ['.json'],
                          path: Constants.rootStoragePath),
                    ),
                    leadingIconSvgPath: 'assets/icons/hard-disk.svg',
                    title: 'Internal Storage',
                  ),
                  StorageTile(
                    onTap: () => _router.pushNamed(
                      AppRoutes.filesListingRoute.name,
                      extra: FileSelectionConfig(
                          onFileClick: _onFileClick,
                          limitToExtensions: ['.json'],
                          path: Constants.downloadsStoragePath),
                    ),
                    leadingIconSvgPath: 'assets/icons/downloads.svg',
                    title: 'Downloads',
                  ),
                  StorageTile(
                    onTap: () => _router.pushNamed(
                      AppRoutes.filesListingRoute.name,
                      extra: FileSelectionConfig(
                          onFileClick: _onFileClick,
                          limitToExtensions: ['.json'],
                          path: Constants.documentsStoragePath),
                    ),
                    leadingIconSvgPath: 'assets/icons/documents.svg',
                    title: 'Documents',
                  ),
                ],
              ),
            ),
            const BannerAdd(),
          ],
        ),
      ),
    );
  }

  void _onFileClick(RelativeRect position, File file) {
    if (!Utility.isJsonFile(file)) throw Exception('Dev error: file must be JSON');
    showMenu(context: context, position: position, items: [
      PopupMenuItem(
        child: const ListTile(
            leading: Icon(Icons.visibility_outlined),
            title: Text('JSON Viewer'),
            dense: true),
        onTap: () => GoRouter.of(context)
            .pushNamed(AppRoutes.jsonViewer.name, extra: {'file': file}),
      ),
      PopupMenuItem(
        child: const ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('JSON Editor'),
            dense: true),
        onTap: () => GoRouter.of(context)
            .pushNamed(AppRoutes.jsonEditor.name, extra: {'file': file}),
      ),
    ]);
  }
}

// ─── Recent files section ─────────────────────────────────────────────────────
class _RecentFilesSection extends StatelessWidget {
  final List<File> files;
  final Function(RelativeRect, File) onFileClick;
  final VoidCallback onClearAll;
  final Function(File) onRemove;

  const _RecentFilesSection({
    required this.files,
    required this.onFileClick,
    required this.onClearAll,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? Constants.darkGreen : Constants.green600;
    final cardBg = isDark ? Constants.darkCard  : Colors.white.withOpacity(0.7);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 20, right: 8, bottom: 6),
          child: Row(
            children: [
              Text(
                'Recent',
                style: TextStyle(
                    color: accent, fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              TextButton(
                onPressed: onClearAll,
                child: Text('Clear all',
                    style: TextStyle(color: accent.withOpacity(0.7), fontSize: 12)),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 88,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: files.length,
            itemBuilder: (context, index) {
              final file = files[index];
              final name = file.path.split('/').last;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTapUp: (details) => onFileClick(
                    RelativeRect.fromLTRB(
                        details.globalPosition.dx, details.globalPosition.dy, 0, 0),
                    file,
                  ),
                  onLongPress: () => onRemove(file),
                  child: Container(
                    width: 110,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: isDark ? Constants.darkBorder : Constants.green300,
                          width: 1),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          Constants.fileIcons['json']!,
                          width: 28,
                          fit: BoxFit.fitWidth,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Constants.darkText : Colors.black87,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 2),
          child: Text(
            'Long press a card to remove from recents',
            style: TextStyle(
                fontSize: 10,
                color: isDark ? Constants.darkSubtext.withOpacity(0.5) : Colors.black38),
          ),
        ),
      ],
    );
  }
}
