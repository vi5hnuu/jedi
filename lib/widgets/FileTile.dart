import 'dart:io';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:jedi/utils/Constants.dart';
import 'package:jedi/utils/utility.dart';

class FileTile extends StatelessWidget {
  final FileSystemEntity file;
  final bool enabled;
  final bool selected;
  final Function(Offset)? onPress;

  const FileTile({
    super.key,
    required this.file,
    this.enabled = true,
    this.selected = false,
    this.onPress,
  });

  @override
  Widget build(BuildContext context) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final tileColor = isDark
        ? Constants.darkCard
        : Constants.green500.withOpacity(0.1);
    final selColor  = isDark
        ? Constants.darkGreen.withOpacity(0.2)
        : Colors.green.withOpacity(0.15);
    final textColor = isDark ? Constants.darkText : Colors.black87;
    final subColor  = isDark ? Constants.darkSubtext : Colors.black54;

    final fileIcon = Constants.fileIcons[file is Directory ? 'folder' : 'json'];
    final name     = file.path.split('/').last;

    String? subtitle;
    if (file is File) {
      try {
        final f    = file as File;
        final size = Utility.bytesToSize(f.lengthSync());
        final mod  = f.lastModifiedSync();
        subtitle   = '$size · ${_formatDate(mod)}';
      } catch (_) {}
    }

    return GestureDetector(
      onTapUp: onPress != null
          ? (d) => onPress!(d.globalPosition)
          : null,
      onLongPress: file is File ? () => _showInfoDialog(context) : null,
      child: ListTile(
        enabled: enabled,
        selected: selected,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        splashColor: isDark ? Constants.darkGreenLt.withOpacity(0.2) : Constants.green300,
        tileColor: tileColor,
        selectedTileColor: selColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: fileIcon != null
            ? Image.asset(fileIcon, width: 32, fit: BoxFit.fitWidth)
            : Icon(
                file is Directory
                    ? FontAwesomeIcons.solidFolder
                    : FontAwesomeIcons.file,
                color: file is Directory ? Colors.amber : Colors.orange,
              ),
        title: Text(
          name,
          style: TextStyle(
              color: textColor,
              fontFamily: 'oxanium',
              fontWeight: FontWeight.w500),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: subtitle != null
            ? Text(subtitle,
                style: TextStyle(
                    color: subColor, fontSize: 11, fontFamily: 'oxanium'))
            : null,
      ),
    );
  }

  void _showInfoDialog(BuildContext context) {
    if (file is! File) return;
    final f    = file as File;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    FileStat? stat;
    int? bytes;
    try {
      stat  = f.statSync();
      bytes = f.lengthSync();
    } catch (_) {}

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: isDark ? Constants.darkSurface : Colors.white,
        title: Text(f.path.split('/').last,
            style: TextStyle(
                color: isDark ? Constants.darkText : Colors.black87,
                fontFamily: 'oxanium')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow('Path', f.path, isDark),
            if (bytes != null) _InfoRow('Size', Utility.bytesToSize(bytes), isDark),
            if (stat != null) ...[
              _InfoRow('Modified', _formatDate(stat.modified), isDark),
              _InfoRow('Accessed', _formatDate(stat.accessed), isDark),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }

  static String _formatDate(DateTime dt) {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d     = DateTime(dt.year, dt.month, dt.day);
    final diff  = today.difference(d).inDays;

    if (diff == 0) return 'Today ${_t(dt)}';
    if (diff == 1) return 'Yesterday ${_t(dt)}';
    if (diff < 7)  return '${diff}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static String _t(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  const _InfoRow(this.label, this.value, this.isDark);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Constants.darkSubtext : Colors.black54,
                  fontFamily: 'oxanium')),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Constants.darkText : Colors.black87,
                  fontFamily: 'oxanium',
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
