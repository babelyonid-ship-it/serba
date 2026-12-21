# frozen_string_literal: true

require 'rubocop_spec_helper'

require_relative '../../../../rubocop/cop/gettext/string_concatenation'

RSpec.describe RuboCop::Cop::Gettext::StringConcatenation, feature_category: :internationalization do
  let(:message) { 'Do not concatenate or interpolate translated strings. Use a single string with placeholders.' }

  it 'flags a translated string followed by a string literal' do
    expect_offense(<<~RUBY)
      _('a') + 'b'
      ^^^^^^^^^^^^ #{message}
    RUBY
  end

  it 'flags a string literal followed by a translated string' do
    expect_offense(<<~RUBY)
      'a' + _('b')
      ^^^^^^^^^^^^ #{message}
    RUBY
  end

  it 'flags two translated strings' do
    expect_offense(<<~RUBY)
      _('a') + _('b')
      ^^^^^^^^^^^^^^^ #{message}
      s_('N|a') + n_('b', 'c', 1)
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
    RUBY
  end

  it 'flags appending a translated string to a string literal' do
    expect_offense(<<~RUBY)
      "a" << _('b')
      ^^^^^^^^^^^^^ #{message}
    RUBY
  end

  it 'flags appending to a translated string' do
    expect_offense(<<~RUBY)
      _('a') << 'b'
      ^^^^^^^^^^^^^ #{message}
    RUBY
  end

  it 'flags interpolated translated strings' do
    expect_offense(<<~'RUBY')
      "#{_('a')} #{b}"
       ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
      "#{_('a')} b"
       ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
      "<p>#{_('a')}</p>"
          ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
    RUBY
  end

  it 'flags multiple interpolated translated strings separated by whitespace' do
    expect_offense(<<~'RUBY')
      "#{_('a')} #{_('b')}"
       ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
                 ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
    RUBY
  end

  it 'flags interpolated translated strings in strings split across lines' do
    expect_offense(<<~'RUBY')
      "#{_('a')} " \
       ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
        "#{_('b')}"
         ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
      "#{_('a')} " \
       ^^^^^^^^^ Do not concatenate or interpolate translated strings. Use a single string with placeholders.
        "b"
    RUBY
  end

  it 'does not flag a non-string operand' do
    expect_no_offenses(<<~RUBY)
      statistic_icon('plus', 'info') + _('New file')
      _('New file') + icon
      icon + _('New file')
    RUBY
  end

  it 'does not flag calls without an argument' do
    expect_no_offenses(<<~RUBY)
      _('a').+
      _('a').<<
    RUBY
  end

  it 'does not flag array appends' do
    expect_no_offenses(<<~RUBY)
      errors << _('x')
      @errors << _('x')
    RUBY
  end

  it 'does not flag formatting of translated strings' do
    expect_no_offenses(<<~RUBY)
      _('x') % {}
      format(_('x'), a: 1)
    RUBY
  end

  it 'does not flag a solely interpolated translated string' do
    expect_no_offenses(<<~'RUBY')
      "#{_('x')}"
    RUBY
  end

  it 'does not flag plain string literals' do
    expect_no_offenses(<<~'RUBY')
      'a' + 'b'
      "a #{b}"
      "a
      b"
    RUBY
  end
end
