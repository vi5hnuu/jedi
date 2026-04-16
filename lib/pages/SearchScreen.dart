import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/state/json-files-state/jsonFiles_bloc.dart';
import 'package:jedi/state/theme_cubit.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/utility.dart';
import 'package:jedi/widgets/BannerAdd.dart';
import 'package:jedi/widgets/FileTile.dart';
import 'package:rxdart/rxdart.dart';

class SearchScreen extends StatefulWidget {
  SearchScreen({Key? key})
      : super(key: key ?? const ValueKey<String>('SearchScreen'));

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final JsonFilesBloc _bloc = BlocProvider.of<JsonFilesBloc>(context);
  final BehaviorSubject<String> _searchSubject = BehaviorSubject();
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _searchSubject
        .debounceTime(const Duration(milliseconds: 400))
        .listen((value) {
      if (!mounted) return;
      if (value.isNotEmpty) {
        _bloc.add(SearchFile(path: Constants.rootStoragePath, nameLike: value));
      } else {
        _bloc.add(const ResetSearch());
      }
    }, cancelOnError: false);

    // Auto-focus the search field
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final appBarBg = isDark ? Constants.darkAppBar : Constants.green400;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: appBarBg,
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
        ],
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              onChanged: (v) => _searchSubject.sink.add(v),
              style: TextStyle(
                  color: isDark ? Constants.darkText : Constants.green100,
                  fontSize: 16,
                  fontFamily: 'oxanium'),
              decoration: InputDecoration(
                hintText: 'Search JSON files…',
                hintStyle: TextStyle(
                    color: isDark
                        ? Constants.darkSubtext.withOpacity(0.6)
                        : Constants.green100.withOpacity(0.6)),
                border: InputBorder.none,
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Constants.green100),
                        onPressed: () {
                          _ctrl.clear();
                          _searchSubject.sink.add('');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
      body: BlocBuilder<JsonFilesBloc, JsonFilesState>(
        buildWhen: (prev, cur) => prev.searchStream != cur.searchStream,
        builder: (context, state) {
          final searchStream = state.searchStream;
          return Column(
            children: [
              Expanded(
                child: searchStream == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.manage_search,
                                size: 64,
                                color: isDark
                                    ? Constants.darkBorder
                                    : Constants.green300),
                            const SizedBox(height: 12),
                            Text(
                              'Search for JSON files by name',
                              style: TextStyle(
                                  color: isDark
                                      ? Constants.darkSubtext
                                      : Constants.green600),
                            ),
                          ],
                        ),
                      )
                    : StreamBuilder<List<File>>(
                        stream: searchStream,
                        builder: (context, snapshot) {
                          final files = snapshot.data ?? [];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                child: Text(
                                  '${files.length} file${files.length == 1 ? '' : 's'} found',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Constants.darkSubtext
                                          : Colors.black54),
                                ),
                              ),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: files.length,
                                  itemBuilder: (context, index) {
                                    final file = files[index];
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      child: FileTile(
                                        file: file,
                                        onPress: (offset) => _onFileClick(
                                          RelativeRect.fromLTRB(
                                              offset.dx, offset.dy, 0, 0),
                                          file,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              const BannerAdd(),
            ],
          );
        },
      ),
    );
  }

  void _onFileClick(RelativeRect position, File file) {
    if (!Utility.isJsonFile(file)) throw Exception('Dev error: must be JSON');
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

  @override
  void dispose() {
    _bloc.add(const ResetSearch());
    _searchSubject.close();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }
}
