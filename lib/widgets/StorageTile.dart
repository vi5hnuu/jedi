import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:jedi/utils/Constants.dart';

class StorageTile extends StatelessWidget {
  final String leadingIconSvgPath;
  final String title;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsets? padding;

  const StorageTile({
    super.key,
    this.onTap,
    this.padding,
    required this.leadingIconSvgPath,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final tileColor = isDark
        ? Constants.darkCard
        : Colors.white.withOpacity(0.5);
    final textColor = isDark ? Constants.darkText : Colors.black87;
    final splashCol = isDark
        ? Constants.darkGreen.withOpacity(0.2)
        : Constants.green200;

    return Padding(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        onTap: onTap,
        shape: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
              color: isDark ? Constants.darkBorder : Colors.transparent,
              width: isDark ? 1 : 0),
        ),
        splashColor: splashCol,
        tileColor: tileColor,
        leading: SvgPicture.asset(
          leadingIconSvgPath,
          fit: BoxFit.contain,
          height: 28,
          colorFilter: isDark
              ? const ColorFilter.mode(Constants.darkSubtext, BlendMode.srcIn)
              : null,
        ),
        title: Text(
          title,
          style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 17,
              fontFamily: 'oxanium'),
        ),
        trailing: trailing ??
            Icon(Icons.chevron_right,
                color: isDark ? Constants.darkSubtext : Colors.black38),
      ),
    );
  }
}
