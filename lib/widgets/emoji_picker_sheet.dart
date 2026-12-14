import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';
import 'tool_ui.dart';

/// Catégories d'emojis proposées. WhatsApp utilise les 1 à 3 emojis d'un
/// sticker pour le classer et le proposer dans la recherche.
const Map<String, List<String>> kEmojiCategories = {
  'Émotions': [
    '😀',
    '😂',
    '🤣',
    '😊',
    '🥹',
    '😍',
    '🥰',
    '😘',
    '😎',
    '🤩',
    '🥳',
    '😇',
    '🙂',
    '🙃',
    '😉',
    '😏',
    '😌',
    '😴',
    '🤔',
    '🤨',
    '🙄',
    '😬',
    '😮',
    '😱',
    '😭',
    '😢',
    '😡',
    '🤬',
    '🤯',
    '😳',
    '🥺',
    '😈',
    '🤡',
    '💀',
    '👻',
    '🤖',
  ],
  'Amour': [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '💔',
    '💕',
    '💖',
    '💗',
    '💘',
    '💝',
    '💋',
    '😻',
    '🌹',
    '💐',
  ],
  'Gestes': [
    '👍',
    '👎',
    '👏',
    '🙌',
    '🙏',
    '💪',
    '✌️',
    '🤝',
    '👌',
    '🤙',
    '👋',
    '🫶',
    '🤞',
    '☝️',
    '👉',
    '🤷',
    '🤦',
    '🙈',
    '🙉',
    '🙊',
  ],
  'Fête': [
    '🎉',
    '🎊',
    '🎂',
    '🎁',
    '🥂',
    '🍾',
    '🎈',
    '🔥',
    '✨',
    '💯',
    '⭐',
    '🌟',
    '⚡',
    '💥',
    '🎵',
    '🎶',
    '🏆',
    '👑',
  ],
  'Animaux': [
    '🐶',
    '🐱',
    '🐭',
    '🐰',
    '🦊',
    '🐻',
    '🐼',
    '🦁',
    '🐯',
    '🐵',
    '🐸',
    '🐷',
    '🐔',
    '🦄',
    '🐝',
    '🦋',
    '🐢',
    '🐍',
  ],
  'Food': [
    '🍕',
    '🍔',
    '🍟',
    '🌭',
    '🍿',
    '🍩',
    '🍪',
    '🍫',
    '🍰',
    '🍦',
    '☕',
    '🍵',
    '🍺',
    '🍻',
    '🍷',
    '🥤',
    '🍉',
    '🥑',
  ],
  'Divers': [
    '👀',
    '💤',
    '💩',
    '💬',
    '❓',
    '❗',
    '✅',
    '❌',
    '⏰',
    '📱',
    '💻',
    '🎮',
    '⚽',
    '🏀',
    '🚗',
    '✈️',
    '🌍',
    '☀️',
    '🌧️',
    '❄️',
    '💸',
    '💰',
    '📸',
    '🎤',
  ],
};

/// Nom affiché d'une catégorie (la clé de [kEmojiCategories] sert d'identifiant).
String emojiCategoryLabel(String id) => switch (id) {
  'Émotions' => tr.emojiCatEmotions,
  'Amour' => tr.emojiCatLove,
  'Gestes' => tr.emojiCatGestures,
  'Fête' => tr.emojiCatParty,
  'Animaux' => tr.emojiCatAnimals,
  'Food' => tr.emojiCatFood,
  _ => tr.emojiCatMisc,
};

/// Ouvre le sélecteur ; renvoie la nouvelle liste (1 à 3) ou null si annulé.
Future<List<String>?> showEmojiPicker(
  BuildContext context, {
  required List<String> initial,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _EmojiPickerSheet(initial: initial),
  );
}

/// Un seul emoji (tampon du studio). Null si annulé.
Future<String?> showSingleEmojiPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _SingleEmojiSheet(),
  );
}

class _SingleEmojiSheet extends StatefulWidget {
  const _SingleEmojiSheet();

  @override
  State<_SingleEmojiSheet> createState() => _SingleEmojiSheetState();
}

class _SingleEmojiSheetState extends State<_SingleEmojiSheet> {
  int _category = 0;

  @override
  Widget build(BuildContext context) {
    final names = kEmojiCategories.keys.toList();
    final emojis = kEmojiCategories[names[_category]]!;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: StikioColors.lavande,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            SegmentTabs(
              labels: [for (final n in names) emojiCategoryLabel(n)],
              selected: _category,
              onSelect: (i) => setState(() => _category = i),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 56,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemCount: emojis.length,
                itemBuilder: (_, i) => InkWell(
                  borderRadius: BorderRadius.circular(StikioRadius.md),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(context, emojis[i]);
                  },
                  child: Center(
                    child: Text(
                      emojis[i],
                      style: const TextStyle(fontSize: 30),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmojiPickerSheet extends StatefulWidget {
  const _EmojiPickerSheet({required this.initial});
  final List<String> initial;

  @override
  State<_EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<_EmojiPickerSheet> {
  late final List<String> _selected = List<String>.from(widget.initial);
  String _category = kEmojiCategories.keys.first;

  void _toggle(String e) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.contains(e)) {
        _selected.remove(e);
      } else if (_selected.length < StickerItem.maxEmojis) {
        _selected.add(e);
      } else {
        _selected
          ..removeAt(0)
          ..add(e);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final emojis = kEmojiCategories[_category]!;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.66,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: StikioColors.lavande,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Text(
                context.l.stickerEmojis,
                style: StikioTypography.subtitle(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                context.l.emojiHint,
                style: StikioTypography.caption(context),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (var i = 0; i < StickerItem.maxEmojis; i++) ...[
                    GestureDetector(
                      onTap: i < _selected.length
                          ? () => _toggle(_selected[i])
                          : null,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: i < _selected.length
                              ? StikioColors.white
                              : StikioColors.lavandeDisabled,
                          borderRadius: BorderRadius.circular(StikioRadius.md),
                          border: Border.all(
                            color: i < _selected.length
                                ? StikioColors.violet
                                : StikioColors.lavande,
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          i < _selected.length ? _selected[i] : '',
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  const Spacer(),
                  Text(
                    '${_selected.length}/${StickerItem.maxEmojis}',
                    style: StikioTypography.bodyBold(
                      context,
                      color: StikioColors.violet,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (final c in kEmojiCategories.keys) ...[
                    StickerChip(
                      label: emojiCategoryLabel(c),
                      selected: c == _category,
                      onTap: () => setState(() => _category = c),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 52,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemCount: emojis.length,
                itemBuilder: (_, i) {
                  final e = emojis[i];
                  final sel = _selected.contains(e);
                  return GestureDetector(
                    onTap: () => _toggle(e),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      decoration: BoxDecoration(
                        color: sel ? StikioColors.lavande : Colors.transparent,
                        borderRadius: BorderRadius.circular(StikioRadius.md),
                        border: Border.all(
                          color: sel ? StikioColors.violet : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: StickerButton(
                label: context.l.confirm,
                icon: Icons.check_rounded,
                expanded: true,
                onPressed: _selected.isEmpty
                    ? null
                    : () => Navigator.pop(context, _selected),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
