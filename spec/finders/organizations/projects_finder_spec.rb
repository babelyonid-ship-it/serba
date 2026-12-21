# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::ProjectsFinder, feature_category: :groups_and_projects do
  describe '#execute' do
    # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- linked groups come from the default organization
    let_it_be(:default_organization) { create(:organization, :default) }
    # rubocop:enable Gitlab/RSpec/AvoidCreateDefaultOrganization
    let_it_be(:user) { create(:user) }
    let_it_be(:organization) { create(:organization) }
    let_it_be(:linked_group) { create(:group, :public, organization: default_organization) }
    let_it_be(:linked_subgroup) { create(:group, :private, parent: linked_group) }
    let_it_be(:linked_group_project) { create(:project, :private, group: linked_group) }
    let_it_be(:linked_subgroup_project) { create(:project, :private, group: linked_subgroup) }
    let_it_be(:organization_project) { create(:project, :private, organization: organization) }

    let(:current_user) { user }
    let(:params) { { organization: organization } }

    subject(:projects) { described_class.new(current_user: current_user, params: params).execute }

    before_all do
      create(:project, :private, group: create(:group, :private, organization: default_organization),
        developers: user)
      linked_group.add_developer(user)
      organization_project.add_developer(user)
    end

    it { is_expected.to contain_exactly(organization_project) }

    context 'when the organization links a group' do
      before_all do
        create(:organization_linked_group, organization: organization, group: linked_group)
      end

      it { is_expected.to contain_exactly(organization_project) }

      it 'uses the same query as ProjectsFinder' do
        expected = ::ProjectsFinder.new(current_user: current_user, params: { organization: organization }).execute

        expect(projects.to_sql).to eq(expected.to_sql)
      end

      context 'when include_linked_group is false' do
        let(:params) { { organization: organization, include_linked_group: false } }

        it { is_expected.to contain_exactly(organization_project) }
      end

      context 'when include_linked_group is true' do
        let(:params) { { organization: organization, include_linked_group: true } }

        it 'returns projects in the linked group tree alongside projects in the organization' do
          is_expected.to contain_exactly(linked_group_project, linked_subgroup_project, organization_project)
        end

        context 'when the user is not a member of the linked group' do
          let(:current_user) { create(:user) }

          it { is_expected.to be_empty }

          context 'when a linked group project is public' do
            let_it_be(:public_linked_project) { create(:project, :public, group: create(:group, parent: linked_group)) }

            it { is_expected.to contain_exactly(public_linked_project) }
          end
        end

        context 'when the org_linked_group release is disabled' do
          before do
            stub_organization_release(org_linked_group: false)
          end

          it { is_expected.to contain_exactly(organization_project) }
        end
      end
    end

    context 'without the organization param' do
      let(:params) { {} }

      it 'does not filter by organization' do
        is_expected.to include(linked_group_project, organization_project)
      end
    end
  end
end
