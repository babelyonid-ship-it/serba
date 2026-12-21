# frozen_string_literal: true

require 'spec_helper'

# The unit spec in spec/support_specs stubs the document, so this checks the wait against a real page.
RSpec.describe 'be_axe_clean loading wait', :js, feature_category: :tooling do
  def add_spinner(to:, remove_after_ms: nil)
    page.execute_script(<<~JS, to, remove_after_ms)
      const spinner = document.createElement('span');
      spinner.className = 'gl-spinner';
      spinner.setAttribute('role', 'img');
      spinner.style.cssText = 'display: inline-block; width: 16px; height: 16px';
      document.getElementById(arguments[0]).append(spinner);
      if (arguments[1] !== null) setTimeout(() => spinner.remove(), arguments[1]);
    JS
  end

  before do
    visit new_user_session_path
    page.execute_script(<<~JS)
      document.body.insertAdjacentHTML('beforeend', '<div id="axe-checked"></div><div id="axe-unchecked"></div>');
    JS
  end

  it 'ignores a loading indicator outside the checked content' do
    add_spinner(to: 'axe-unchecked')

    expect(page).to be_axe_clean.within('#axe-checked')
  end

  it 'waits for a loading indicator in the checked content to go', :aggregate_failures do
    add_spinner(to: 'axe-checked', remove_after_ms: 2000)

    expect(page).to have_css('#axe-checked .gl-spinner', wait: 0)
    expect(page).to be_axe_clean.within('#axe-checked')
    expect(page).to have_no_css('#axe-checked .gl-spinner', wait: 0)
  end

  it 'fails when a loading indicator stays in the checked content' do
    add_spinner(to: 'axe-checked')

    using_wait_time(1) do
      expect { expect(page).to be_axe_clean.within('#axe-checked') }
        .to raise_error(Capybara::ExpectationNotMet, /be_axe_clean: .*still shows a loading indicator/)
    end
  end
end
