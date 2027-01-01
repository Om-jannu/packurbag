import 'package:material_ui/material_ui.dart';

/// What the user chose when the PDF font lacks some characters.
enum PdfChoice { pdf, text }

class UnsupportedCharactersDialog extends StatelessWidget {
  const UnsupportedCharactersDialog({super.key, required this.characters, this.alternative = 'Share as text'});
  final Set<String> characters;

  /// The label of the other choice, which also ends the sentence in the body.
  final String alternative;

  @override
  Widget build(BuildContext context) {
    final shown = characters.take(8).join(' ');
    final more = characters.length > 8 ? ' …' : '';
    return AlertDialog(
      title: const Text("Some characters may not print"),
      content: Text(
        'The PDF font has no letters for: $shown$more\n\n'
        'They would show up blank. $alternative instead?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, PdfChoice.pdf),
          child: const Text('Share anyway'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, PdfChoice.text),
          child: Text(alternative),
        ),
      ],
    );
  }
}
