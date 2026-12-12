// 62: YouTube Music search suggestions become the default, once.
//
// Run with: flutter test test/suggestion_default_test.dart

import 'package:Bloomee/services/plugin_bootstrap_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _itunes = 'search-suggestion-provider.bloomfactory.itunessearchsuggestions';
const _mb = 'search-suggestion-provider.bloomfactory.musicbrainzsuggestions';
const _yt = ytMusicSuggestionId;

void main() {
  const all = [_itunes, _mb, _yt];

  test('iTunes users move to YouTube Music once', () {
    expect(pickSuggestionPlugin(current: _itunes, installed: all, defaulted: false), _yt);
  });

  test('already on YouTube Music: unchanged', () {
    expect(pickSuggestionPlugin(current: _yt, installed: all, defaulted: false), _yt);
  });

  test('new install (nothing picked) gets YouTube Music', () {
    expect(pickSuggestionPlugin(current: null, installed: all, defaulted: false), _yt);
    expect(pickSuggestionPlugin(current: '', installed: all, defaulted: true), _yt);
  });

  test('after the switch, a later pick of iTunes stays', () {
    expect(pickSuggestionPlugin(current: _itunes, installed: all, defaulted: true), _itunes);
  });

  test('YouTube Music not installed yet: current kept, else first one', () {
    expect(pickSuggestionPlugin(current: _mb, installed: [_itunes, _mb], defaulted: false), _mb);
    expect(pickSuggestionPlugin(current: null, installed: [_itunes, _mb], defaulted: false), _itunes);
    expect(pickSuggestionPlugin(current: null, installed: const [], defaulted: false), isNull);
  });

  test('picked plugin uninstalled: back to YouTube Music', () {
    expect(pickSuggestionPlugin(current: _mb, installed: [_itunes, _yt], defaulted: true), _yt);
  });
}
