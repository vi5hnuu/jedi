import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/services/recent_files_service.dart';
import 'package:jedi/singletons/AdsSingleton.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/widgets/json_syntax_highlighter.dart';

// ─── Thresholds ───────────────────────────────────────────────────────────────
const int _kFormatMaxBytes = 2 * 1024 * 1024;  // 2 MB  → format JSON
const int _kWarnBytes      = 5 * 1024 * 1024;  // 5 MB  → warn before loading
const int _kMaxLines       = 500000;            // 500 K → stop accumulating more

// ─── Isolate message types ────────────────────────────────────────────────────
class _ViewResult {
  final List<String>? lines;
  final String? error;
  final bool isFormatted; // whether JSON was decoded+formatted
  const _ViewResult({this.lines, this.error, this.isFormatted = false});
}

// ─── Isolate entry point ──────────────────────────────────────────────────────
/// Runs inside an isolate.  Sends batches of [_ViewResult] then a null sentinel.
Future<void> _processJsonForView(List<Object> args) async {
  final File   file      = args[0] as File;
  final SendPort port    = args[1] as SendPort;
  final bool   formatMode= args[2] as bool;

  const batchSize = 500;

  try {
    Stream<String> lineStream;
    bool isFormatted = false;

    if (formatMode) {
      final source  = await file.readAsString();
      final decoded = jsonDecode(source);
      final pretty  = const JsonEncoder.withIndent('  ').convert(decoded);
      lineStream    = Stream.fromIterable(pretty.split('\n'));
      isFormatted   = true;
    } else {
      // Stream raw lines – never loads the whole file into memory
      lineStream = file
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
    }

    final batch = <String>[];
    await for (final line in lineStream) {
      batch.add(line);
      if (batch.length >= batchSize) {
        port.send(_ViewResult(lines: List<String>.from(batch), isFormatted: isFormatted));
        batch.clear();
        await Future.delayed(Duration.zero); // yield to event loop
      }
    }
    if (batch.isNotEmpty) {
      port.send(_ViewResult(lines: List<String>.from(batch), isFormatted: isFormatted));
    }
    port.send(null); // sentinel: done
  } catch (e) {
    String msg;
    if (e is FormatException) {
      msg = e.message;
      if (e.offset != null) {
        // Compute human-readable line/column from offset
        try {
          final src = await file.readAsString();
          final before = src.substring(0, e.offset!);
          final lines  = before.split('\n');
          msg += '\n↳ Line ${lines.length}, column ${lines.last.length + 1}';
        } catch (_) {}
      }
    } else {
      msg = 'Failed to read file: $e';
    }
    port.send(_ViewResult(error: msg));
    port.send(null);
  }
}

// ─── Widget ───────────────────────────────────────────────────────────────────
class JsonViewer extends StatefulWidget {
  final File jsonFile;
  const JsonViewer({Key? key, required this.jsonFile}) : super(key: key);

  @override
  State<JsonViewer> createState() => _JsonViewerState();
}

class _JsonViewerState extends State<JsonViewer> {
  final ScrollController _scroll = ScrollController();

  // ── State ──────────────────────────────────────────────────────────────
  final List<String> _allLines = [];
  bool   _isLoading    = true;
  bool   _truncated    = false; // file was larger than _kMaxLines
  String? _error;
  bool   _isFormatted  = false; // whether lines are pretty-printed JSON

  // ── Search ─────────────────────────────────────────────────────────────
  bool   _searchVisible  = false;
  String _searchQuery    = '';
  List<int> _matchIndices = [];
  int    _currentMatch   = -1;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  // ── Isolate ─────────────────────────────────────────────────────────────
  Isolate? _isolate;

  // ── Line height estimate for jump-to ────────────────────────────────────
  static const double _lineH = 20.0;

  @override
  void initState() {
    super.initState();
    RecentFilesService().add(widget.jsonFile);
    _checkAndLoad();
  }

  // ── Loading ─────────────────────────────────────────────────────────────
  Future<void> _checkAndLoad() async {
    final size = widget.jsonFile.lengthSync();
    if (size > _kWarnBytes && mounted) {
      final proceed = await _showSizeWarning(size);
      if (!mounted) return;
      if (!proceed) { GoRouter.of(context).pop(); return; }
    }
    _startLoading(size <= _kFormatMaxBytes);
  }

  Future<bool> _showSizeWarning(int bytes) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Large File'),
            content: Text(
              'This file is ${_fmtSize(bytes)}.\n\n'
              'Files above 5 MB are shown as raw text without JSON formatting. '
              'Very large files may take a moment to load.',
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Open Anyway')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _startLoading(bool formatMode) async {
    final port = ReceivePort();
    _isolate = await Isolate.spawn(
      _processJsonForView,
      [widget.jsonFile, port.sendPort, formatMode],
    );

    port.listen((data) {
      if (!mounted) return;
      if (data == null) {
        setState(() => _isLoading = false);
        port.close();
        return;
      }
      final result = data as _ViewResult;
      if (result.error != null) {
        setState(() { _error = result.error; _isLoading = false; });
        return;
      }
      // Accumulate lines; stop at _kMaxLines
      if (_allLines.length < _kMaxLines) {
        final remaining = _kMaxLines - _allLines.length;
        final toAdd = result.lines!.length <= remaining
            ? result.lines!
            : result.lines!.sublist(0, remaining);
        setState(() {
          _allLines.addAll(toAdd);
          _isFormatted = result.isFormatted;
          if (result.lines!.length > remaining) {
            _truncated  = true;
            _isLoading  = false;
            _isolate?.kill(priority: Isolate.immediate);
          }
        });
      }
    });
  }

  // ── Search ──────────────────────────────────────────────────────────────
  void _runSearch(String query) {
    setState(() { _searchQuery = query; });
    if (query.isEmpty) {
      setState(() { _matchIndices = []; _currentMatch = -1; });
      return;
    }
    final lower = query.toLowerCase();
    final matches = <int>[];
    for (int i = 0; i < _allLines.length; i++) {
      if (_allLines[i].toLowerCase().contains(lower)) matches.add(i);
    }
    setState(() {
      _matchIndices  = matches;
      _currentMatch  = matches.isEmpty ? -1 : 0;
    });
    if (_matchIndices.isNotEmpty) _scrollToLine(_matchIndices[0]);
  }

  void _nextMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() { _currentMatch = (_currentMatch + 1) % _matchIndices.length; });
    _scrollToLine(_matchIndices[_currentMatch]);
  }

  void _prevMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() {
      _currentMatch = (_currentMatch - 1 + _matchIndices.length) % _matchIndices.length;
    });
    _scrollToLine(_matchIndices[_currentMatch]);
  }

  void _scrollToLine(int lineIndex) {
    if (!_scroll.hasClients) return;
    final offset = (lineIndex * _lineH).clamp(
        0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(offset,
        duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
  }

  // ── Helpers ─────────────────────────────────────────────────────────────
  static String _fmtSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _toggleSearch() {
    setState(() {
      _searchVisible = !_searchVisible;
      if (!_searchVisible) {
        _searchCtrl.clear();
        _matchIndices = [];
        _currentMatch = -1;
        _searchQuery  = '';
      } else {
        Future.delayed(const Duration(milliseconds: 100),
            () => _searchFocus.requestFocus());
      }
    });
  }

  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final theme       = Theme.of(context);
    final isDark      = theme.brightness == Brightness.dark;
    final brightness  = theme.brightness;
    final accentColor = isDark ? Constants.darkGreen : Constants.green600;
    final bgColor     = isDark ? Constants.darkBg    : Constants.green100;
    final surfaceColor= isDark ? Constants.darkSurface: Colors.white;

    return Scaffold(
      appBar: AppBar(
        title: const Text('JSON Viewer'),
        actions: [
          // ── Format mode badge ──────────────────────────────────────
          if (!_isLoading && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _isFormatted
                      ? accentColor.withOpacity(0.2)
                      : Colors.orange.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _isFormatted ? 'FORMATTED' : 'RAW',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: _isFormatted ? accentColor : Colors.orange,
                  ),
                ),
              ),
            ),
          // ── Search toggle ─────────────────────────────────────────
          if (!_isLoading && _error == null)
            IconButton(
              icon: Icon(_searchVisible ? Icons.search_off : Icons.search),
              tooltip: 'Search in file',
              onPressed: _toggleSearch,
            ),
          // ── Switch to editor ──────────────────────────────────────
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Open in Editor',
            onPressed: () => GoRouter.of(context).replaceNamed(
              AppRoutes.jsonEditor.name,
              extra: {'file': widget.jsonFile},
            ),
          ),
          // ── Jump to top ───────────────────────────────────────────
          IconButton(
            icon: const Icon(Icons.vertical_align_top),
            tooltip: 'Jump to top',
            onPressed: _scroll.hasClients
                ? () => _scroll.jumpTo(_scroll.position.minScrollExtent)
                : null,
          ),
          // ── Jump to bottom ────────────────────────────────────────
          if (!_isLoading)
            IconButton(
              icon: const Icon(Icons.vertical_align_bottom),
              tooltip: 'Jump to bottom',
              onPressed: () =>
                  _scroll.jumpTo(_scroll.position.maxScrollExtent),
            )
          else
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SpinKitThreeBounce(color: Constants.green100, size: 12),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Search bar ───────────────────────────────────────────────
          if (_searchVisible) _buildSearchBar(surfaceColor, accentColor, isDark),
          // ── Truncation notice ────────────────────────────────────────
          if (_truncated)
            Container(
              width: double.infinity,
              color: Colors.orange.shade700,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'Showing first ${(_kMaxLines / 1000).toStringAsFixed(0)}K lines. File too large to display fully.',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          // ── Content ──────────────────────────────────────────────────
          Expanded(child: _buildContent(brightness, bgColor, accentColor, isDark)),
        ],
      ),
    );
  }

  Widget _buildSearchBar(Color surfaceColor, Color accentColor, bool isDark) {
    final textColor = isDark ? Constants.darkText : Colors.black87;
    return Container(
      color: surfaceColor,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              style: TextStyle(color: textColor, fontFamily: 'oxanium'),
              decoration: InputDecoration(
                hintText: 'Search in file…',
                hintStyle: TextStyle(color: textColor.withOpacity(0.5)),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: accentColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: accentColor, width: 2),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onChanged: _runSearch,
            ),
          ),
          const SizedBox(width: 8),
          if (_matchIndices.isNotEmpty) ...[
            Text(
              '${_currentMatch + 1}/${_matchIndices.length}',
              style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 12),
            ),
            IconButton(
                icon: const Icon(Icons.keyboard_arrow_up),
                onPressed: _prevMatch,
                tooltip: 'Previous match'),
            IconButton(
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: _nextMatch,
                tooltip: 'Next match'),
          ] else if (_searchQuery.isNotEmpty)
            const Text('No matches', style: TextStyle(color: Colors.red, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildContent(Brightness brightness, Color bgColor, Color accentColor, bool isDark) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 12),
              Text(
                'Invalid JSON',
                style: TextStyle(
                    color: Colors.red,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SelectableText(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: isDark ? Constants.darkSubtext : Colors.black54,
                    fontSize: 13,
                    fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
      );
    }

    if (_allLines.isEmpty && _isLoading) {
      return Center(child: SpinKitThreeBounce(color: accentColor));
    }

    if (_allLines.isEmpty) {
      return const Center(child: Text('Empty file'));
    }

    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.all(12),
          itemCount: _allLines.length + (_isLoading ? 1 : 0),
          itemBuilder: (context, index) {
            // Loading sentinel at the end
            if (index == _allLines.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                    child: SpinKitThreeBounce(color: accentColor, size: 16)),
              );
            }

            final line = _allLines[index];
            final isCurrentMatch = _matchIndices.isNotEmpty &&
                _currentMatch >= 0 &&
                _matchIndices[_currentMatch] == index;
            final isAnyMatch = _matchIndices.contains(index);

            return Container(
              color: isCurrentMatch
                  ? Colors.yellow.withOpacity(isDark ? 0.25 : 0.4)
                  : isAnyMatch
                      ? Colors.yellow.withOpacity(isDark ? 0.1 : 0.15)
                      : null,
              child: RichText(
                text: highlightJsonLine(line, brightness),
                textScaler: const TextScaler.linear(1.0),
              ),
            );
          },
        ),
        // ── Line count badge ──────────────────────────────────────────
        if (_allLines.isNotEmpty)
          Positioned(
            top: 4,
            right: 4,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_allLines.length} lines',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ── Cleanup ──────────────────────────────────────────────────────────────
  @override
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _scroll.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    // Trigger interstitial AFTER user closes the viewer
    AdsSingleton().dispatch(LoadInterstitialAd());
    super.dispose();
  }
}
