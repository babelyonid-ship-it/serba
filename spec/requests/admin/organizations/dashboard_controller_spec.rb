# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Admin::Organizations::DashboardController, feature_category: :organization do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:other_organization) { create(:organization) }
  let_it_be(:admin) { create(:admin) }
  let_it_be(:organization_owner) { create(:user, :organization_owner, organization: organization) }
  let_it_be(:regular_user) { create(:user) }

  # Use without_current_organization metadata to ensure current organization isn't stubbed.
  # This enables testing Current.organization resolution from path params.
  describe 'GET /o/:organization_path/admin', :without_current_organization do
    subject(:request) { get organization_admin_root_path(organization) }

    let(:other_organization_request) { get organization_admin_root_path(other_organization) }

    it_behaves_like 'an organization admin area request'

    context 'when user is an instance admin', :enable_admin_mode do
      before do
        sign_in(admin)
      end

      it 'renders the organization admin dashboard content' do
        request

        expect(response.body).to include(_('Organization overview'))
      end
    end

    context 'when user is an organization owner' do
      before do
        sign_in(organization_owner)
      end

      it 'renders the organization admin dashboard content' do
        request

        expect(response.body).to include(_('Organization overview'))
      end

      it 'sets the data context with the organization from the path and the user' do
        expect(Gitlab::Current::DataContext).to receive(:new)
          .with(organization: organization, user: organization_owner).and_call_original

        request
      end

      context 'when the current organization is already assigned' do
        before do
          stub_current_organization(organization)
        end

        it 'does not assign it again and still sets the data context', :aggregate_failures do
          expect(Current).not_to receive(:organization=)
          expect(Gitlab::Current::DataContext).to receive(:new)
            .with(organization: organization, user: organization_owner).and_call_original

          request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'with records scoped to the organization' do
        let_it_be(:project) { create(:project, organization: organization) }
        let_it_be(:group) { create(:group, organization: organization) }
        let_it_be(:member) { create(:user, :with_namespace, organization: organization) }

        let_it_be(:other_project) { create(:project, organization: other_organization) }
        let_it_be(:other_group) { create(:group, organization: other_organization) }
        let_it_be(:other_member) { create(:user, :with_namespace, organization: other_organization) }

        it 'shows records belonging to the organization' do
          request

          expect(response.body).to include(project.full_name)
          expect(response.body).to include(group.full_name)
          expect(response.body).to include(member.name)
        end

        it 'does not show records belonging to another organization' do
          request

          expect(response.body).not_to include(other_project.full_name)
          expect(response.body).not_to include(other_group.full_name)
          expect(response.body).not_to include(other_member.name)
        end

        context 'when a count is unavailable' do
          before do
            allow(Gitlab::Database::Count).to receive(:approximate_counts_for_organization)
              .and_return({ User => 1, Group => 1 })
          end

          it 'still renders the page with a fallback for the missing count' do
            get organization_admin_root_path(organization)

            expect(response).to have_gitlab_http_status(:ok)
            expect(response.body).to include(_('This count is currently unavailable.'))
          end
        end
      end

      context 'with a linked group' do
        # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- linked groups come from the default organization
        let_it_be(:default_organization) { create(:organization, :default) }
        # rubocop:enable Gitlab/RSpec/AvoidCreateDefaultOrganization
        let_it_be(:linked_organization) { create(:organization) }
        let_it_be(:linked_owner) { create(:user, :organization_owner, organization: linked_organization) }
        let_it_be(:linked_group) { create(:group, organization: default_organization) }
        let_it_be(:linked_subgroup) { create(:group, parent: linked_group, organization: default_organization) }
        let_it_be(:unlinked_group) { create(:group, organization: default_organization) }

        before_all do
          create(:organization_linked_group, organization: linked_organization, group: linked_group)
        end

        before do
          sign_in(linked_owner)
        end

        it 'shows and counts the linked group tree' do
          get organization_admin_root_path(linked_organization)

          expect(response.body).to include(linked_group.full_name, linked_subgroup.full_name)
          expect(response.body).not_to include(unlinked_group.full_name)
          groups_title = Nokogiri::HTML(response.body).css('[data-testid="crud-title"]')
            .find { |title| title.text.include?(s_('AdminArea|Groups')) }
          expect(groups_title.at_css('[data-testid="crud-count"]').text.strip).to eq('2')
        end

        it 'shows the count as unavailable when counting the linked tree is cancelled' do
          allow(Organizations::LinkedGroup).to receive(:group_tree_count_for).and_raise(ActiveRecord::QueryCanceled)

          get organization_admin_root_path(linked_organization)

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to include(_('This count is currently unavailable.'))
        end

        it 'skips counting the linked tree when the organization groups count is unavailable' do
          allow(Gitlab::Database::Count).to receive(:approximate_counts_for_organization)
            .and_return({ Project => 0, User => 1 })
          expect(Organizations::LinkedGroup).not_to receive(:group_tree_count_for)

          get organization_admin_root_path(linked_organization)

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to include(_('This count is currently unavailable.'))
        end

        it 'does not count the linked group tree twice once the group is transferred in' do
          Group.id_in([linked_group.id, linked_subgroup.id]).update_all(organization_id: linked_organization.id)

          get organization_admin_root_path(linked_organization)

          groups_title = Nokogiri::HTML(response.body).css('[data-testid="crud-title"]')
            .find { |title| title.text.include?(s_('AdminArea|Groups')) }
          expect(groups_title.at_css('[data-testid="crud-count"]').text.strip).to eq('2')
        end
      end

      context 'when X-GitLab-Organization-ID header is provided' do
        it 'uses organization from path, not header' do
          header_organization = create(:organization)

          get organization_admin_root_path(organization),
            headers: { 'X-GitLab-Organization-ID' => header_organization.id.to_s }

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end
end
