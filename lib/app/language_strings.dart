abstract final class LingferLanguageStrings {
  static const japanese = (
    label: '日语示例',
    body: '朝、川沿いの道を歩いていると、橋の向こうに小さな図書館が見えた。',
    translation: '清晨沿河散步时，我看见桥的那头有一座小图书馆。',
  );
  static const european = (
    label: '法语示例',
    body:
        'Ce matin, en longeant la rivière, j’ai aperçu une petite bibliothèque de l’autre côté du pont.',
    translation: '今天早晨，我沿着河岸走，望见桥对面有一座小图书馆。',
  );
  static const chinese = (
    label: '古文与白话示例',
    body: '晨起，循溪而行。过桥数十步，始见书舍。',
    translation: '清晨起身，沿着小溪往前走。过桥又走了几十步，才看见书舍。',
  );
  static const other = (
    label: '其他外语示例 · 韩语',
    body: '아침에 강을 따라 걷다가 다리 건너편에 작은 도서관이 보였다.',
    translation: '早晨沿河走着走着，桥对面出现了一座小图书馆。',
  );
  static const sharedSense = 'significant · 形容词，显著的';
  static const shortTranslation = '多次试验的结果均显示，差异具有统计学意义。';
  static String current(String label) => '原文语言，$label';
  static String description(String label, String effect) => '$label，$effect';
}
