import 'package:flutter/material.dart';

/// Tekst voor in knoppen: wordt kleiner als hij niet past, in plaats van afgekapt te worden
/// (op kleine schermen of met grote systeemtekst).
class BtnText extends StatelessWidget {
  const BtnText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, softWrap: false, style: style, textAlign: textAlign),
      );
}
