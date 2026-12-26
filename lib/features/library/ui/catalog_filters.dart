import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/booklist_repository.dart';

@immutable
class CatalogFilters {
  const CatalogFilters({this.tier, this.genre, this.length});
  final String? tier, genre, length;
  bool accepts(BooklistItem item) =>
      (tier == null || tier == item.tierLabel) &&
      (genre == null || genre == item.genre) &&
      (length == null || length == item.lengthLabel);

  List<String> get labels => [?tier, ?genre, ?length];
}

class CatalogControls extends StatelessWidget {
  const CatalogControls({
    required this.search,
    required this.items,
    required this.filters,
    required this.quick,
    required this.onQuick,
    required this.onSearch,
    required this.onFilters,
    super.key,
  });
  final TextEditingController search;
  final List<BooklistItem> items;
  final CatalogFilters filters;
  final int quick;
  final ValueChanged<int> onQuick;
  final ValueChanged<CatalogFilters> onFilters;
  final VoidCallback onSearch;

  Future<void> _filter(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final updated = await LingferBottomSheetShell.show<CatalogFilters>(
      context: context,
      builder: (_) => _FilterSheet(items: items, initial: filters),
    );
    if (context.mounted && updated != null) onFilters(updated);
  }

  Widget _searchBar(BuildContext context, LingferPalette p) {
    final field = CupertinoSearchTextField(
      key: const ValueKey('catalog_search'),
      controller: search,
      placeholder: LingferCatalogStrings.search,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      backgroundColor: p.surface,
      itemColor: p.inkSecondary,
      style: TextStyle(color: p.ink, fontSize: 16),
      placeholderStyle: TextStyle(color: p.inkSecondary, fontSize: 16),
      onChanged: (_) => onSearch(),
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
      onSuffixTap: () {
        search.clear();
        onSearch();
      },
    );
    final button = CupertinoButton(
      key: const ValueKey('catalog_filters'),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onPressed: () => _filter(context),
      child: Text(
        LingferCatalogStrings.filters(filters.labels.length),
        style: TextStyle(
          fontSize: 15,
          color: p.brand,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final unit = MediaQuery.textScalerOf(context).scale(16);
        if (bounds.maxWidth < unit * 11 + 40) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              Align(alignment: Alignment.centerRight, child: button),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 8),
            button,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchBar(context, p),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final (i, label) in LingferCatalogStrings.quick.indexed)
              _Option(
                label: label,
                selected: quick == i,
                onTap: () => onQuick(i),
              ),
          ],
        ),
        if (filters.labels.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => onFilters(const CatalogFilters()),
              child: Text(
                '${filters.labels.join(' · ')}   ×',
                style: TextStyle(fontSize: 14, color: p.brand),
              ),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    return Semantics(
      selected: selected,
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 6),
        onPressed: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? p.brand : p.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? p.onBrand : p.ink,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.items, required this.initial});
  final List<BooklistItem> items;
  final CatalogFilters initial;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? tier = widget.initial.tier,
      genre = widget.initial.genre,
      length = widget.initial.length;
  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    Widget group(
      String title,
      Iterable<String> labels,
      String? selected,
      ValueChanged<String?> update,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final label in <String?>{
              null,
              ...labels.where((l) => l.isNotEmpty),
            })
              _Option(
                label: label ?? '不限',
                selected: selected == label,
                onTap: () => setState(() => update(label)),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
    return LingferBottomSheetShell(
      title: '筛选原著',
      maxHeightFactor: 0.9,
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => setState(() {
          tier = null;
          genre = null;
          length = null;
        }),
        child: Text('重置', style: TextStyle(color: p.brand, fontSize: 15)),
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          group(
            '参考难度',
            widget.items.map((i) => i.tierLabel),
            tier,
            (v) => tier = v,
          ),
          group(
            '题材',
            widget.items.map((i) => i.genre),
            genre,
            (v) => genre = v,
          ),
          group('篇幅', const ['短篇', '中篇', '长篇'], length, (v) => length = v),
          Text(
            '短篇少于 1 万词，中篇为 1 至 6 万词。难度按本机词典估算。',
            style: TextStyle(color: p.inkSecondary, fontSize: 13),
          ),
          const SizedBox(height: 18),
          LingferPrimaryButton(
            label: '应用筛选',
            onPressed: () => Navigator.of(
              context,
            ).pop(CatalogFilters(tier: tier, genre: genre, length: length)),
          ),
        ],
      ),
    );
  }
}
