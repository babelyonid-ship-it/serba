# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Analytics::DevopsAdoption::SnapshotsResolver, feature_category: :devops_reports do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:snapshot) { create(:devops_adoption_snapshot, namespace: group) }

  subject(:resolved_snapshots) do
    resolve(described_class, obj: enabled_namespace, ctx: { current_user: current_user })
  end

  before do
    stub_licensed_features(instance_level_devops_adoption: true, group_level_devops_adoption: true)
  end

  context 'with a display namespace' do
    let_it_be(:enabled_namespace) do
      create(:devops_adoption_enabled_namespace, namespace: group, display_namespace: group)
    end

    let_it_be(:current_user) { create(:user, reporter_of: group) }

    it 'returns the snapshots' do
      expect(resolved_snapshots).to contain_exactly(snapshot)
    end

    context 'when the user is a guest of the display namespace' do
      let_it_be(:current_user) { create(:user, guest_of: group) }

      it 'returns no snapshots' do
        expect(resolved_snapshots.items).to be_empty
      end
    end
  end

  context 'without a display namespace', :enable_admin_mode do
    let_it_be(:enabled_namespace) do
      create(:devops_adoption_enabled_namespace, namespace: group, display_namespace: nil)
    end

    let_it_be(:current_user) { create(:admin) }

    it 'returns the snapshots' do
      expect(resolved_snapshots).to contain_exactly(snapshot)
    end

    context 'when the user is not an admin' do
      let_it_be(:current_user) { create(:user) }

      it 'returns no snapshots' do
        expect(resolved_snapshots.items).to be_empty
      end
    end
  end
end
