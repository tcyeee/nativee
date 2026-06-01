import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/translation/translator.dart';

void main() {
  test('TranslationException.toString returns its message', () {
    expect(TranslationException('模型加载失败').toString(), '模型加载失败');
  });

  test('ModelState has loading, ready, error', () {
    expect(ModelState.values, [ModelState.loading, ModelState.ready, ModelState.error]);
  });
}
