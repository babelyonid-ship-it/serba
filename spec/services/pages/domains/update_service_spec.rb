# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Pages::Domains::UpdateService, feature_category: :pages do
  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:pages_domain) { create(:pages_domain) }

  let(:params) do
    attributes_for(:pages_domain, :with_trusted_chain).slice(:key, :certificate).tap do |params|
      params[:user_provided_key] = params.delete(:key)
      params[:user_provided_certificate] = params.delete(:certificate)
    end
  end

  subject(:service) { described_class.new(pages_domain.project, user, params) }

  context 'when the user does not have the required permissions' do
    it 'does not update the pages domain' do
      expect(service.execute(pages_domain)).to be_nil
    end
  end

  context 'when the user has the required permissions' do
    before do
      pages_domain.project.add_maintainer(user)
    end

    context 'when it updates the domain successfully' do
      it 'updates the domain' do
        expect(service.execute(pages_domain)).to be true
      end
    end

    context 'when it fails to update the domain' do
      let(:params) { { user_provided_certificate: 'blabla' } }

      it 'does not update a pages domain' do
        expect(service.execute(pages_domain)).to be(false)
      end
    end
  end
end
