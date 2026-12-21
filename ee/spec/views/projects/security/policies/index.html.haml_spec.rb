# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "projects/security/policies/index", feature_category: :security_policy_management do
  let(:user) { project.first_owner }
  let(:project) { create(:project) }

  before do
    sign_in(user)
    render template: 'projects/security/policies/index', locals: { project: project }
  end

  it 'renders the security policies list root' do
    expect(rendered).to have_css('#js-security-policies-list')
  end

  it 'passes the namespace path as a data attribute' do
    expect(rendered).to have_css(
      "#js-security-policies-list[data-namespace-path='#{project.full_path}']"
    )
  end

  # The list reads these permissions from `Namespace.userPermissions` instead.
  it 'does not pass the permission data attributes', :aggregate_failures do
    expect(rendered).to have_no_css('#js-security-policies-list[data-disable-scan-policy-update]')
    expect(rendered).to have_no_css('#js-security-policies-list[data-disable-security-policy-project]')
  end
end
