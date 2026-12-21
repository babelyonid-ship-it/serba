# frozen_string_literal: true

require 'rubocop_spec_helper'

require_relative '../../../../rubocop/cop/gettext/leading_trailing_whitespace'

RSpec.describe RuboCop::Cop::Gettext::LeadingTrailingWhitespace, feature_category: :internationalization do
  it 'flags leading whitespace in _()' do
    expect_offense(<<~'RUBY')
      _(' Hello')
        ^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags trailing whitespace in _()' do
    expect_offense(<<~'RUBY')
      _('Hello ')
        ^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags whitespace in s_() and N_()' do
    expect_offense(<<~'RUBY')
      s_('Hello ')
         ^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
      N_(' Hello')
         ^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags whitespace in the singular and plural arguments of n_()' do
    expect_offense(<<~'RUBY')
      n_('%d item ', '%d items', count)
         ^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
      n_('%d item', ' %d items', count)
                    ^^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'does not check the count argument of n_()' do
    expect_no_offenses(<<~'RUBY')
      n_('%d item', '%d items', ' ')
    RUBY
  end

  it 'flags whitespace after the namespace in s_()' do
    expect_offense(<<~'RUBY')
      s_('Namespace| Hello')
         ^^^^^^^^^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
      s_('Add passkey| Hello')
         ^^^^^^^^^^^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags whitespace before the namespace in s_()' do
    expect_offense(<<~'RUBY')
      s_(' Namespace|Hello')
         ^^^^^^^^^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags tabs and newlines' do
    expect_offense(<<~'RUBY')
      _("Hello\n")
        ^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
      _("\tHello")
        ^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'flags whitespace in a string split across lines' do
    expect_offense(<<~'RUBY')
      _('Hello ' \
        ^^^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
        'world ')
    RUBY
  end

  it 'flags a safe-navigation call' do
    expect_offense(<<~'RUBY')
      foo&._('Hello ')
             ^^^^^^^^ Translatable strings must not have leading or trailing whitespace.
    RUBY
  end

  it 'does not flag clean strings' do
    expect_no_offenses(<<~'RUBY')
      _('Hello')
      _('Hello world')
      s_('Namespace|Hello')
      n_('%d item', '%d items', count)
      N_('Hello')
    RUBY
  end

  it 'does not flag strings split across lines with whitespace inside' do
    expect_no_offenses(<<~'RUBY')
      _('Hello ' \
        'world')
    RUBY
  end

  it 'does not treat an un-namespaced pipe as a namespace' do
    expect_no_offenses(<<~'RUBY')
      _('a | b')
      _('Example: (feature|hotfix)/.*')
    RUBY
  end

  it 'does not flag dynamic arguments' do
    expect_no_offenses(<<~'RUBY')
      _(var)
      _("Hello #{name} ")
      _(CONSTANT)
      _(foo.bar)
    RUBY
  end

  it 'does not flag empty strings or missing arguments' do
    expect_no_offenses(<<~'RUBY')
      _('')
      _
      s_('Namespace|')
    RUBY
  end
end
