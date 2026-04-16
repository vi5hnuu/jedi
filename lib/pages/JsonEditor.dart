import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:animated_tree_view/animated_tree_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:jedi/extensions/map-entensions.dart';
import 'package:jedi/routes.dart';
import 'package:jedi/services/recent_files_service.dart';
import 'package:jedi/singletons/AdsSingleton.dart';
import 'package:jedi/singletons/NotificationService.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/utility.dart';
import 'package:rxdart/rxdart.dart';
import 'package:uuid/uuid.dart';

// ─── Thresholds ───────────────────────────────────────────────────────────────
const int _kEditorWarnBytes = 1 * 1024 * 1024; // 1 MB

// ─── Enums & Models ───────────────────────────────────────────────────────────
final _uuid = const Uuid();

enum ValueType { primitive, list, object }

class _IsolateResult {
  final List<TreeNode<NodeData>>? data;
  final String? error;
  const _IsolateResult({this.data, this.error});
}

class NodeData {
  String? key;
  dynamic value;
  ValueType valueType;
  ValueType? rootType;
  Map<String, dynamic>? extras;

  NodeData({this.rootType, required this.valueType, this.value, this.key, this.extras});

  bool isKeyUpdated(String nodeKey) {
    if (extras?['updated']?[nodeKey] == null) return false;
    return (extras?['updated']?[nodeKey] as Map).containsKey('key');
  }

  bool isValueUpdated(String nodeKey) {
    if (extras?['updated']?[nodeKey] == null) return false;
    return (extras?['updated']?[nodeKey] as Map).containsKey('value');
  }
}

class ActionStatus {
  final bool? loading;
  final String? error;
  const ActionStatus({this.loading, this.error});
  bool isLoading() => loading == true;
  bool isError() => error != null;
}

// ─── Undo / Redo ──────────────────────────────────────────────────────────────
class _UndoRedoAction {
  final TreeNode<NodeData> node;
  final bool isKey; // true = key changed, false = value changed
  final dynamic oldValue;
  final dynamic newValue;
  const _UndoRedoAction({
    required this.node,
    required this.isKey,
    required this.oldValue,
    required this.newValue,
  });
}

class _UndoRedoStack {
  static const int _max = 50;
  final _undo = <_UndoRedoAction>[];
  final _redo = <_UndoRedoAction>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void push(_UndoRedoAction action) {
    _undo.add(action);
    _redo.clear();
    if (_undo.length > _max) _undo.removeAt(0);
  }

  _UndoRedoAction? undo() {
    if (!canUndo) return null;
    final a = _undo.removeLast();
    _redo.add(a);
    return a;
  }

  _UndoRedoAction? redo() {
    if (!canRedo) return null;
    final a = _redo.removeLast();
    _undo.add(a);
    return a;
  }
}

// ─── Tree helpers (run in isolate) ───────────────────────────────────────────
TreeNode<NodeData> _createNode(String? dataKey, dynamic value) {
  final node = TreeNode<NodeData>(
    key: _uuid.v4(),
    data: NodeData(
      key: dataKey,
      valueType: value is List
          ? ValueType.list
          : (value is Map ? ValueType.object : ValueType.primitive),
    ),
  );
  if (value is! List && value is! Map) {
    node.data!.value = value;
  } else {
    node.addAll(_getNodes(value));
  }
  return node;
}

List<TreeNode<NodeData>> _getNodes(dynamic jsonData, [TreeNode? parent]) {
  final nodes = <TreeNode<NodeData>>[];
  if (jsonData is Map) {
    jsonData.forEach((key, value) {
      // No key sanitisation – store keys exactly as they appear in JSON
      final node = _createNode(key as String, value);
      parent?.add(node);
      nodes.add(node);
    });
  } else if (jsonData is List) {
    for (int i = 0; i < jsonData.length; i++) {
      final node = _createNode(null, jsonData[i]);
      node.data?.extras = {'index': i};
      nodes.add(node);
    }
  } else {
    nodes.add(_createNode(null, jsonData));
  }
  return nodes;
}

Future<void> _jsonNodesInChunks(List<Object> args) async {
  final File file      = args[0] as File;
  final SendPort port  = args[1] as SendPort;
  try {
    final jsonData     = jsonDecode(await file.readAsString());
    final rootNodeType = jsonData is Map
        ? ValueType.object
        : (jsonData is List ? ValueType.list : ValueType.primitive);
    final nodes = _getNodes(jsonData);
    nodes.forEach((n) => n.data!.rootType = rootNodeType);

    for (int i = 0; i < nodes.length; i += 20) {
      port.send(_IsolateResult(data: nodes.sublist(i, min(nodes.length, i + 20))));
      await Future.delayed(const Duration(milliseconds: 500));
    }
    port.send(null);
  } catch (e) {
    port.send(_IsolateResult(
        error: e is FormatException ? e.message : 'Failed to read JSON file'));
    port.send(null);
  }
}

// ─── Serialisation ────────────────────────────────────────────────────────────
dynamic serializeNode(TreeNode<NodeData> node) {
  final data = node.data!;
  if (data.key == null && data.value == null) return _serializeDummyNode(node);
  if (data.valueType == ValueType.primitive) {
    return data.key != null ? {data.key: data.value} : data.value;
  } else if (data.valueType == ValueType.list) {
    final list = <dynamic>[];
    for (var child in node.children.values) {
      list.add(serializeNode(child as TreeNode<NodeData>));
    }
    return data.key != null ? {data.key: list} : list;
  } else {
    final map = <String, dynamic>{};
    for (var child in node.children.values) {
      final s = serializeNode(child as TreeNode<NodeData>) as Map;
      map.put(s.keys.first as String, s.values.first);
    }
    return data.key != null ? {data.key: map} : map;
  }
}

dynamic _serializeDummyNode(TreeNode<NodeData> node) {
  if (node.data!.valueType == ValueType.list) {
    return [
      for (final child in node.children.values)
        serializeNode(child as TreeNode<NodeData>)
    ];
  } else {
    final map = <String, dynamic>{};
    for (var child in node.children.values) {
      final s = serializeNode(child as TreeNode<NodeData>) as Map;
      map.put(s.keys.first as String, s.values.first);
    }
    return map;
  }
}

Future<String> serializeTree(List<TreeNode<NodeData>> tree) async {
  if (tree.isEmpty) return '';
  final serialized = tree.map(serializeNode).toList();
  if (tree.first.data!.rootType == ValueType.object) {
    final map = Map.fromEntries(serialized.map(
        (item) => MapEntry((item as Map).keys.first as String, item.values.first)));
    return jsonEncode(map);
  } else if (tree.first.data!.rootType == ValueType.list) {
    return jsonEncode(serialized);
  }
  return jsonEncode(serialized.first);
}

// ─── Editor Widget ────────────────────────────────────────────────────────────
class JsonEditor extends StatefulWidget {
  final File jsonFile;
  const JsonEditor({super.key, required this.jsonFile});

  @override
  State<JsonEditor> createState() => _JsonEditorState();
}

class _JsonEditorState extends State<JsonEditor> {
  late final GoRouter _router = GoRouter.of(context);

  final _contentStream = BehaviorSubject<List<TreeNode<NodeData>>>();
  final ValueNotifier<bool> _streamDone = ValueNotifier(false);
  Isolate? _isolate;
  ActionStatus _saveStatus = const ActionStatus();
  final _undoRedo = _UndoRedoStack();

  // Track expand/collapse for the root call
  final ValueKey _treeKey = const ValueKey('json_tree');

  @override
  void initState() {
    super.initState();
    RecentFilesService().add(widget.jsonFile);
    _checkSizeAndLoad();
  }

  // ── Size warning ────────────────────────────────────────────────────────
  Future<void> _checkSizeAndLoad() async {
    final size = widget.jsonFile.lengthSync();
    if (size > _kEditorWarnBytes && mounted) {
      final choice = await _showEditorSizeWarning(size);
      if (!mounted) return;
      if (choice == 'viewer') {
        _router.replaceNamed(AppRoutes.jsonViewer.name,
            extra: {'file': widget.jsonFile});
        return;
      }
      if (choice == 'cancel') { _router.pop(); return; }
    }
    _startLoading();
  }

  Future<String?> _showEditorSizeWarning(int bytes) {
    final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Large File'),
        content: Text(
          'This file is $mb MB. The editor builds a full in-memory tree '
          'and may be slow for very large files.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: const Text('Cancel')),
          OutlinedButton(
              onPressed: () => Navigator.pop(ctx, 'viewer'),
              child: const Text('Open as Viewer')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'editor'),
              child: const Text('Open Editor Anyway')),
        ],
      ),
    );
  }

  Future<void> _startLoading() async {
    if (!Utility.isJsonFile(widget.jsonFile) || !widget.jsonFile.existsSync()) {
      NotificationService.showSnackbar(text: 'Invalid JSON file', color: Colors.red);
      _router.pop();
      return;
    }
    final port = ReceivePort();
    _isolate = await Isolate.spawn(_jsonNodesInChunks, [widget.jsonFile, port.sendPort]);

    port.listen((data) {
      if (_contentStream.isClosed) return;
      if (data == null) {
        _contentStream.close();
        _streamDone.value = true;
        port.close();
      } else if ((data as _IsolateResult).error != null) {
        _contentStream.addError(data.error!);
        _contentStream.close();
        _streamDone.value = true;
      } else {
        _contentStream.add(
            (_contentStream.valueOrNull ?? [])..addAll(data.data!));
      }
    });
  }

  // ── Save ────────────────────────────────────────────────────────────────
  Future<void> _saveFile() async {
    // Confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Changes'),
        content: Text(
            'Overwrite "${widget.jsonFile.path.split('/').last}"?\n'
            'This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.green),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      setState(() => _saveStatus = const ActionStatus(loading: true));
      final data = await serializeTree(_contentStream.value);
      await widget.jsonFile.writeAsString(data, mode: FileMode.write, flush: true);
      setState(() => _saveStatus = const ActionStatus());
      NotificationService.showSnackbar(text: 'Saved successfully', color: Colors.green);
    } catch (e) {
      setState(() => _saveStatus = ActionStatus(error: 'Failed to save'));
      NotificationService.showSnackbar(text: 'Failed to save JSON', color: Colors.red);
    }
  }

  // ── Copy to clipboard ───────────────────────────────────────────────────
  Future<void> _copyToClipboard() async {
    try {
      await Clipboard.setData(
          ClipboardData(text: await serializeTree(_contentStream.value)));
      NotificationService.showSnackbar(
          text: 'JSON copied to clipboard', color: Colors.green);
    } catch (e) {
      NotificationService.showSnackbar(
          text: 'Failed to copy', color: Colors.red);
    }
  }

  // ── Undo / Redo ─────────────────────────────────────────────────────────
  void _performUndo() {
    final action = _undoRedo.undo();
    if (action == null) return;
    setState(() {
      if (action.isKey) {
        action.node.data!.key = action.oldValue as String?;
      } else {
        action.node.data!.value = action.oldValue;
      }
      _markUpdated(action.node, action.isKey, action.newValue);
    });
    NotificationService.showSnackbar(text: 'Undo');
  }

  void _performRedo() {
    final action = _undoRedo.redo();
    if (action == null) return;
    setState(() {
      if (action.isKey) {
        action.node.data!.key = action.newValue as String?;
      } else {
        action.node.data!.value = action.newValue;
      }
      _markUpdated(action.node, action.isKey, action.oldValue);
    });
    NotificationService.showSnackbar(text: 'Redo');
  }

  // ── Key / Value editing ─────────────────────────────────────────────────
  Future<void> _onKeyChange(TreeNode<NodeData> node) async {
    final currentKey = node.data!.key.toString();
    final ctrl = TextEditingController(text: currentKey);
    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _EditDialog(
        title: 'Edit Key',
        placeholder: 'Enter new key',
        controller: ctrl,
        onUpdate: () {
          final newKey = ctrl.text.trim();
          if (newKey.isEmpty || newKey == currentKey) {
            NotificationService.showSnackbar(
                text: 'Key cannot be empty or the same');
            return;
          }
          _undoRedo.push(_UndoRedoAction(
              node: node, isKey: true, oldValue: currentKey, newValue: newKey));
          node.data!.key = newKey;
          _markUpdated(node, true, currentKey);
          Navigator.pop(ctx, true);
        },
        onCancel: () => Navigator.pop(ctx, false),
      ),
    );
    if (changed == true) setState(() {});
  }

  Future<void> _onValueChange(TreeNode<NodeData> node) async {
    final currentValue = node.data!.value.toString();
    final ctrl = TextEditingController(text: currentValue);
    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _EditDialog(
        title: 'Edit Value',
        placeholder: 'Enter new value',
        controller: ctrl,
        onUpdate: () {
          final newValue = ctrl.text.trim();
          if (newValue.isEmpty || newValue == currentValue) {
            NotificationService.showSnackbar(
                text: 'Value cannot be empty or the same');
            return;
          }
          _undoRedo.push(_UndoRedoAction(
              node: node, isKey: false, oldValue: currentValue, newValue: newValue));
          node.data!.value = newValue;
          _markUpdated(node, false, currentValue);
          Navigator.pop(ctx, true);
        },
        onCancel: () => Navigator.pop(ctx, false),
      ),
    );
    if (changed == true) setState(() {});
  }

  void _markUpdated(TreeNode<NodeData> node, bool isKeyUpdated, dynamic oldValue) {
    node.data!.extras ??= {};
    node.data!.extras!['updated'] ??= {};
    node.data!.extras!['updated'][node.key] ??= {};
    final updEntry = node.data!.extras!['updated'][node.key] as Map;
    final fieldKey = isKeyUpdated ? 'key' : 'value';
    final current  = isKeyUpdated ? node.data!.key : node.data!.value;
    if (updEntry[fieldKey] == current) {
      updEntry.remove(fieldKey);
    } else {
      updEntry[fieldKey] = oldValue;
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;
    final accent  = isDark ? Constants.darkGreen : Constants.green600;
    final indentColor = isDark ? Constants.darkBorder : Constants.green600;

    return Scaffold(
      appBar: AppBar(
        title: ValueListenableBuilder<bool>(
          valueListenable: _streamDone,
          builder: (_, done, __) => done
              ? const Text('JSON Editor')
              : SpinKitPouringHourGlass(
                  color: isDark ? Constants.darkText : Colors.white, size: 24),
        ),
        actions: [
          // ── Undo ────────────────────────────────────────────────────
          ValueListenableBuilder<bool>(
            valueListenable: _streamDone,
            builder: (_, done, __) => IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Undo',
              onPressed: (done && _undoRedo.canUndo) ? _performUndo : null,
            ),
          ),
          // ── Redo ────────────────────────────────────────────────────
          ValueListenableBuilder<bool>(
            valueListenable: _streamDone,
            builder: (_, done, __) => IconButton(
              icon: const Icon(Icons.redo),
              tooltip: 'Redo',
              onPressed: (done && _undoRedo.canRedo) ? _performRedo : null,
            ),
          ),
          // ── Switch to viewer ─────────────────────────────────────────
          IconButton(
            icon: const Icon(Icons.text_snippet_outlined),
            tooltip: 'View as text',
            onPressed: () => _router.replaceNamed(AppRoutes.jsonViewer.name,
                extra: {'file': widget.jsonFile}),
          ),
          // ── Overflow menu ────────────────────────────────────────────
          ValueListenableBuilder<bool>(
            valueListenable: _streamDone,
            builder: (_, done, __) => PopupMenuButton<String>(
              onSelected: (val) {
                switch (val) {
                  case 'save':       _saveFile();       break;
                  case 'copy':       _copyToClipboard();break;
                  case 'expand':     _setTreeExpansion(true);  break;
                  case 'collapse':   _setTreeExpansion(false); break;
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  enabled: done,
                  value: 'save',
                  child: const ListTile(
                      leading: Icon(Icons.save_outlined),
                      title: Text('Save File'),
                      dense: true),
                ),
                PopupMenuItem(
                  enabled: done,
                  value: 'copy',
                  child: const ListTile(
                      leading: Icon(Icons.copy_outlined),
                      title: Text('Copy to Clipboard'),
                      dense: true),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  enabled: done,
                  value: 'expand',
                  child: const ListTile(
                      leading: Icon(Icons.unfold_more),
                      title: Text('Expand All'),
                      dense: true),
                ),
                PopupMenuItem(
                  enabled: done,
                  value: 'collapse',
                  child: const ListTile(
                      leading: Icon(Icons.unfold_less),
                      title: Text('Collapse All'),
                      dense: true),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: StreamBuilder<List<TreeNode<NodeData>>>(
                stream: _contentStream.stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Error: ${snapshot.error}',
                          style: const TextStyle(color: Colors.red)),
                    );
                  }
                  if (!snapshot.hasData) {
                    return Center(child: SpinKitThreeBounce(color: accent));
                  }
                  return TreeView.simple(
                    key: _treeKey,
                    indentation: Indentation(
                        width: 16,
                        style: IndentStyle.roundJoint,
                        thickness: 2,
                        color: indentColor),
                    shrinkWrap: true,
                    showRootNode: false,
                    expansionIndicatorBuilder: (_, tree) => PlusMinusIndicator(
                        tree: tree,
                        alignment: Alignment.centerRight,
                        color: indentColor),
                    expansionBehavior: ExpansionBehavior.none,
                    focusToNewNode: false,
                    tree: TreeNode.root()..addAll(snapshot.data!),
                    builder: (context, node) {
                      final nd = node.data as NodeData;
                      return Padding(
                        key: ValueKey(node.key),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 4),
                        child: GestureDetector(
                          // Long-press on a primitive value → copy it
                          onLongPress: nd.value != null
                              ? () => _copyValueToClipboard(nd.value.toString())
                              : null,
                          child: RichText(
                            text: _buildNodeSpan(
                              node: node as TreeNode<NodeData>,
                              isDark: isDark,
                              onKeyTap: nd.key == null ? null : () => _onKeyChange(node),
                              onValueTap: nd.value == null ? null : () => _onValueChange(node),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            // ── Save overlay ───────────────────────────────────────────
            if (_saveStatus.isLoading())
              Container(
                color: Colors.black54,
                child: const Center(
                    child: SpinKitThreeBounce(color: Colors.green, size: 40)),
              ),
          ],
        ),
      ),
    );
  }

  // ── Expand / Collapse all ────────────────────────────────────────────────
  void _setTreeExpansion(bool expand) {
    final nodes = _contentStream.valueOrNull;
    if (nodes == null) return;
    void recurse(TreeNode<NodeData> node) {
      if (expand) {
        node.expansionNotifier.value = true;
      } else {
        node.expansionNotifier.value = false;
      }
      for (final child in node.children.values) {
        recurse(child as TreeNode<NodeData>);
      }
    }
    setState(() {
      for (final n in nodes) recurse(n);
    });
  }

  // ── Copy individual value ────────────────────────────────────────────────
  void _copyValueToClipboard(String val) {
    Clipboard.setData(ClipboardData(text: val));
    NotificationService.showSnackbar(text: 'Value copied: $val');
  }

  // ── Node text span builder ───────────────────────────────────────────────
  InlineSpan _buildNodeSpan({
    required TreeNode<NodeData> node,
    required bool isDark,
    required VoidCallback? onKeyTap,
    required VoidCallback? onValueTap,
  }) {
    final nd = node.data!;
    final isDummy = nd.key == null && nd.value == null;
    final indexKey = (nd.extras?['index'] is int && node.level == 1)
        ? 'Index ${nd.extras?['index']}'
        : null;
    final keyLabel = nd.key ?? indexKey ?? '';

    final keyColor   = isDark ? Constants.syntaxKeyDark    : Constants.green600;
    final valColor   = isDark ? Constants.syntaxStringDark : Colors.redAccent;
    final updColor   = Colors.orangeAccent;
    final textColor  = isDark ? Constants.darkText         : Colors.black87;
    final bracketCol = isDark ? Constants.syntaxBracketDark: Constants.syntaxBracketLight;

    return TextSpan(children: [
      // Key part
      if (onKeyTap == null)
        TextSpan(
          text: isDummy
              ? (nd.valueType == ValueType.object ? '{…}' : '[…]')
              : keyLabel,
          style: TextStyle(color: bracketCol),
        )
      else
        WidgetSpan(
          child: GestureDetector(
            onTap: onKeyTap,
            child: _Badge(
              text: keyLabel,
              textColor: nd.isKeyUpdated(node.key) ? updColor : keyColor,
              borderColor: nd.isKeyUpdated(node.key) ? updColor : keyColor,
              bgColor: (nd.isKeyUpdated(node.key) ? updColor : keyColor).withOpacity(0.08),
            ),
          ),
        ),
      // Separator
      if (keyLabel.isNotEmpty && nd.value != null)
        TextSpan(
            text: ' : ',
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
      // Value part
      if (nd.value != null)
        WidgetSpan(
          child: GestureDetector(
            onTap: onValueTap,
            onLongPress: () => _copyValueToClipboard(nd.value.toString()),
            child: _Badge(
              text: nd.value.toString(),
              textColor: nd.isValueUpdated(node.key) ? updColor : valColor,
              borderColor: nd.isValueUpdated(node.key) ? updColor : valColor,
              bgColor: (nd.isValueUpdated(node.key) ? updColor : valColor).withOpacity(0.08),
            ),
          ),
        ),
    ]);
  }

  // ── Cleanup ──────────────────────────────────────────────────────────────
  @override
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _contentStream.close();
    _streamDone.dispose();
    // Show ad after user closes editor
    AdsSingleton().dispatch(LoadInterstitialAd());
    super.dispose();
  }
}

// ─── Reusable badge widget ────────────────────────────────────────────────────
class _Badge extends StatelessWidget {
  final String text;
  final Color textColor;
  final Color borderColor;
  final Color bgColor;

  const _Badge({
    required this.text,
    required this.textColor,
    required this.borderColor,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor, width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
      ),
    );
  }
}

// ─── Edit dialog widget ───────────────────────────────────────────────────────
class _EditDialog extends StatelessWidget {
  final String title;
  final String placeholder;
  final TextEditingController controller;
  final VoidCallback onUpdate;
  final VoidCallback onCancel;

  const _EditDialog({
    required this.title,
    required this.placeholder,
    required this.controller,
    required this.onUpdate,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SimpleDialog(
      title: Text(title),
      contentPadding: const EdgeInsets.all(24),
      backgroundColor: isDark ? Constants.darkSurface : Constants.green100,
      children: [
        TextFormField(
          controller: controller,
          autofocus: true,
          style: TextStyle(
              color: isDark ? Constants.darkText : Colors.black87,
              fontFamily: 'oxanium'),
          decoration: InputDecoration(
            hintText: placeholder,
            enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                    color: isDark ? Constants.darkBorder : Constants.green400)),
            focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(
                    color: isDark ? Constants.darkGreen : Constants.green600)),
            border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4))),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(onPressed: onCancel, child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.green),
              onPressed: onUpdate,
              child: const Text('Update'),
            ),
          ],
        ),
      ],
    );
  }
}
