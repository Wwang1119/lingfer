/// Shared by page reflow and local evidence discovery, including older imports.
abstract final class AcademicText {
  static final _heading = RegExp(
    r'^(?:(\d+(?:\.\d+){0,3})\.?\s+)?(abstract|summary|overview|background|introduction|research questions?|objectives?|aims?|materials and methods|methods?|methodology|procedure|participants|experimental (?:setup|design)|data(?: and methods)?|experiments?|results?|findings|discussion|results and discussion|conclusions?|limitations?(?: and future work)?|future work|acknowledg(?:e)?ments?|references|bibliography|appendix(?: [a-z0-9])?|摘要|概述|引言|背景|研究问题|研究目的|方法|研究方法|实验设计|数据|结果|研究结果|讨论|结论|局限性?|研究局限|不足与展望|展望|参考文献|附录)[：:]?$',
    caseSensitive: false,
  );
  static final _numbered = RegExp(
    r'^((?:\d{1,2}(?:\.\d+){0,3}|[IVX]{1,4}))\.?\s+[A-Z\u3400-\u9fff][A-Za-z0-9\u3400-\u9fff ,:\-–—()]{1,75}$',
  );
  static final _caption = RegExp(
    r'^(?:(?:fig(?:ure)?|table|chart|scheme)\.?\s*[A-Za-z]?\d+|[图表圖]\s*\d+)',
    caseSensitive: false,
  );
  static bool caption(String text) => _caption.hasMatch(text.trimLeft());
  static bool heading(String text) => headingLevel(text) != null;

  static int? headingLevel(String title) {
    final text = title.trim();
    if (text.length > 96 || text.contains('\n')) return null;
    final match = _heading.firstMatch(text);
    if (match != null) return match.group(1)?.split('.').length ?? 1;
    if (text.endsWith('.')) return null;
    return _numbered.firstMatch(text)?.group(1)?.split('.').length;
  }
}
