# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "projects/security/sast_configuration/show", feature_category: :static_application_security_testing do
  before do
    @project = build_stubbed(:project)
    render
  end

  it 'renders Vue app root' do
    expect(rendered).to have_css('.js-sast-configuration')
  end
end
