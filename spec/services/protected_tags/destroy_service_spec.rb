# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProtectedTags::DestroyService, feature_category: :compliance_management do
  let(:protected_tag) { create(:protected_tag) }
  let(:project) { protected_tag.project }
  let(:user) { project.first_owner }

  describe '#execute' do
    subject(:service) { described_class.new(project, user) }

    it 'destroy a protected tag' do
      service.execute(protected_tag)

      expect(protected_tag).to be_destroyed
    end

    context 'when the user cannot delete protected tags' do
      let(:user) { create(:user) }

      it 'raises an error and keeps the protected tag', :aggregate_failures do
        expect { service.execute(protected_tag) }.to raise_error(Gitlab::Access::AccessDeniedError)

        expect(protected_tag.reload).to be_persisted
      end
    end
  end
end
