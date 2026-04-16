import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/singletons/NotificationService.dart';
import 'package:jedi/state/json-files-state/jsonFiles_bloc.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/httpStates.dart';
import 'package:jedi/utils/utility.dart';
import 'package:jedi/widgets/FileTile.dart';

enum _SortBy { name, date, size }

class DirectoryFilesListing extends StatefulWidget {
  final String directoryPath;
  final List<String> limitSelectionToExtensions;
  final Function(RelativeRect, File)? onFileClick;
  final List<String>? excludeShowingDirsPath;

  const DirectoryFilesListing({
    super.key,
    required this.directoryPath,
    this.limitSelectionToExtensions = const [],
    this.onFileClick,
    this.excludeShowingDirsPath,
  });

  @override
  State<DirectoryFilesListing> createState() => _DirectoryFilesListingState();
}

class _DirectoryFilesListingState extends State<DirectoryFilesListing> {
  late final JsonFilesBloc _bloc;
  List<String> _pathStack = [];
  _SortBy _sortBy = _SortBy.name;

  @override
  void initState() {
    super.initState();
    _bloc = BlocProvider.of<JsonFilesBloc>(context);
    _pathStack = [widget.directoryPath];
    _loadFiles();
  }

  void _loadFiles() {
    if (_bloc.state.isLoading(forr: HttpStates.LOAD_DIRECTORY_FILES)) return;
    _bloc.add(LoadDirectoryFiles(path: _pathStack.last));
  }

  List<FileSystemEntity> _sorted(List<FileSystemEntity> files) {
    final dirs  = files.whereType<Directory>().toList();
    final items = files.whereType<File>().toList();

    int compareDirs(Directory a, Directory b) =>
        a.path.split('/').last.toLowerCase()
            .compareTo(b.path.split('/').last.toLowerCase());

    switch (_sortBy) {
      case _SortBy.name:
        dirs.sort(compareDirs);
        items.sort((a, b) => a.path.split('/').last.toLowerCase()
            .compareTo(b.path.split('/').last.toLowerCase()));
        break;
      case _SortBy.date:
        dirs.sort(compareDirs);
        items.sort((a, b) =>
            b.statSync().modified.compareTo(a.statSync().modified));
        break;
      case _SortBy.size:
        dirs.sort(compareDirs);
        items.sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
        break;
    }
    return [...dirs, ...items];
  }

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final accent   = isDark ? Constants.darkGreen    : Constants.green600;
    final subtext  = isDark ? Constants.darkSubtext  : Constants.green400;
    final bgCrumb  = isDark ? Constants.darkSurface  : Constants.green200;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_pathStack.length <= 1) {
          GoRouter.of(context).pop();
        } else {
          setState(() {
            _pathStack.removeLast();
            _loadFiles();
          });
        }
      },
      child: BlocConsumer<JsonFilesBloc, JsonFilesState>(
        listenWhen: (prev, cur) => prev != cur,
        buildWhen:  (prev, cur) => prev != cur,
        listener: (context, state) {
          final err = state.getError(forr: HttpStates.LOAD_DIRECTORY_FILES);
          if (err != null) {
            NotificationService.showSnackbar(text: err, color: Colors.red);
            setState(() {
              if (_pathStack.length > 1) _pathStack.removeLast();
            });
            if (_pathStack.isEmpty) GoRouter.of(context).pop();
          }
        },
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Breadcrumb ───────────────────────────────────────────
              _buildBreadcrumb(bgCrumb, accent, subtext),

              // ── Sort bar ─────────────────────────────────────────────
              _buildSortBar(isDark, accent),

              // ── File list ────────────────────────────────────────────
              Expanded(
                child: state.isLoading(forr: HttpStates.LOAD_DIRECTORY_FILES)
                    ? Center(
                        child: SpinKitRipple(
                            size: 72, color: isDark ? Constants.darkGreen : Colors.green))
                    : state.files.isEmpty
                        ? Center(
                            child: Text('No JSON files found',
                                style: TextStyle(color: subtext)))
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 8),
                            itemCount: _sorted(state.files).length,
                            itemBuilder: (context, index) {
                              final file = _sorted(state.files)[index];
                              if (file is Directory &&
                                  widget.excludeShowingDirsPath
                                          ?.contains(file.path) ==
                                      true) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                child: FileTile(
                                  file: file,
                                  onPress: (offset) => _onItemClick(
                                    position: RelativeRect.fromLTRB(
                                        offset.dx, offset.dy, 0, 0),
                                    file: file,
                                  ),
                                  enabled: file is Directory ||
                                      widget.limitSelectionToExtensions.isEmpty ||
                                      widget.limitSelectionToExtensions.contains(
                                          Utility.fileExtension(file as File)),
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBreadcrumb(Color bg, Color accent, Color subtext) {
    // Build readable path segments
    final segments = <String>[];
    for (final p in _pathStack) {
      final name = p.split('/').last;
      segments.add(name.isEmpty ? '/' : name);
    }

    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (int i = 0; i < segments.length; i++) ...[
              GestureDetector(
                onTap: i < _pathStack.length - 1
                    ? () {
                        setState(() {
                          _pathStack = _pathStack.sublist(0, i + 1);
                          _loadFiles();
                        });
                      }
                    : null,
                child: Text(
                  segments[i],
                  style: TextStyle(
                    color: i == segments.length - 1 ? accent : subtext,
                    fontWeight: i == segments.length - 1
                        ? FontWeight.w700
                        : FontWeight.w400,
                    fontSize: 13,
                  ),
                ),
              ),
              if (i < segments.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child:
                      Icon(Icons.chevron_right, size: 14, color: subtext),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSortBar(bool isDark, Color accent) {
    final inactiveColor = isDark ? Constants.darkSubtext : Colors.black45;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Text('Sort: ',
              style: TextStyle(fontSize: 12, color: inactiveColor)),
          ..._SortBy.values.map((s) {
            final label = s.name[0].toUpperCase() + s.name.substring(1);
            final active = _sortBy == s;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => setState(() => _sortBy = s),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: active ? accent.withOpacity(0.15) : Colors.transparent,
                    border: Border.all(
                        color: active ? accent : inactiveColor, width: 1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: active ? accent : inactiveColor,
                      fontWeight:
                          active ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  void _onItemClick(
      {required RelativeRect position, required FileSystemEntity file}) {
    try {
      if (file is Directory) {
        setState(() {
          _pathStack.add(file.path);
          _loadFiles();
        });
        return;
      }
      widget.onFileClick?.call(position, file as File);
    } catch (e) {
      NotificationService.showSnackbar(
          text: 'Something went wrong', color: Colors.red);
    }
  }
}
