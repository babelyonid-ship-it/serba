# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::VirtualRegistries::Maven::RegistriesController, feature_category: :virtual_registry do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private) }

  before do
    stub_config(dependency_proxy: { enabled: true })
    stub_licensed_features(packages_virtual_registry: true)
  end

  describe 'GET #new' do
    subject { get new_group_virtual_registries_maven_registry_path(group) }

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is guest user' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is group member' do
        before_all do
          group.add_maintainer(user)
        end

        it_behaves_like 'returning response status', :ok

        it_behaves_like 'disallowed access to maven virtual registry'
      end
    end
  end

  describe 'POST #create' do
    let(:params) { { maven_registry: { name: 'test registry', description: 'test description' } } }

    subject(:create_request) { post group_virtual_registries_maven_registries_path(group), params: params }

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is guest user' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is maintainer' do
        before_all do
          group.add_maintainer(user)
        end

        it 'redirects to show with success message' do
          expect(create_request).to redirect_to(group_virtual_registries_maven_registry_path(group,
            ::VirtualRegistries::Packages::Maven::Registry.last))
          expect(flash[:notice]).to eq('Maven virtual registry was created')
        end

        context 'with invalid parameters' do
          let(:params) { { maven_registry: { name: '' } } }

          it 'renders the new page with errors' do
            create_request

            expect(response).to have_gitlab_http_status(:ok)
            expect(response.body).to have_css('h1', text: s_('VirtualRegistry|New maven virtual registry'))
            expect(response.body).to have_css('#error_explanation li', text: I18n.t('errors.messages.blank'))
          end
        end
      end
    end
  end

  describe 'GET #show' do
    let_it_be(:maven_registry) { create(:virtual_registries_packages_maven_registry, group:) }

    subject(:get_show) { get group_virtual_registries_maven_registry_path(group, maven_registry) }

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is group member' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :ok

        it 'renders the show page with the registry data' do
          get_show

          registry_data = Gitlab::Json::SafeParser.parse(
            Nokogiri::HTML.parse(response.body).at_css('#js-vue-maven-registry-details')['data-provide']
          )

          expect(registry_data['initialRegistry']).to include(
            'id' => maven_registry.id,
            'name' => maven_registry.name,
            'description' => maven_registry.description
          )
        end

        context 'when the registry does not exist' do
          subject { get group_virtual_registries_maven_registry_path(group, id: non_existing_record_id) }

          it_behaves_like 'returning response status', :not_found
        end

        context 'when the registry belongs to another group' do
          let(:other_group) { create(:group) }
          let(:maven_registry) { create(:virtual_registries_packages_maven_registry, group: other_group) }

          it_behaves_like 'returning response status', :not_found
        end

        it 'pushes createVirtualRegistry: false ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(createVirtualRegistry: false)
        end

        it 'pushes updateVirtualRegistry: false ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(updateVirtualRegistry: false)
        end

        it 'pushes deleteVirtualRegistry: false ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(deleteVirtualRegistry: false)
        end
      end

      context 'when user is group maintainer' do
        before_all do
          group.add_maintainer(user)
        end

        it 'pushes createVirtualRegistry: true ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(createVirtualRegistry: true)
        end

        it 'pushes updateVirtualRegistry: true ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(updateVirtualRegistry: true)
        end

        it 'pushes deleteVirtualRegistry: true ability to frontend' do
          get_show

          expect(response.body).to have_pushed_frontend_ability(deleteVirtualRegistry: true)
        end
      end
    end
  end

  describe 'GET #edit' do
    let_it_be(:maven_registry) { create(:virtual_registries_packages_maven_registry, group:) }

    subject(:get_edit) { get edit_group_virtual_registries_maven_registry_path(group, maven_registry) }

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is guest user' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is group member' do
        before_all do
          group.add_maintainer(user)
        end

        it_behaves_like 'returning response status', :ok

        it_behaves_like 'disallowed access to maven virtual registry'

        it 'renders the edit page with the registry data' do
          get_edit

          expect(response.body).to have_css('h1', text: s_('VirtualRegistry|Edit registry'))
          expect(response.body).to have_field('Name', with: maven_registry.name)
          expect(response.body).to have_field(_('Description (optional)'), with: maven_registry.description)
        end

        context 'when the registry does not exist' do
          subject { get edit_group_virtual_registries_maven_registry_path(group, id: non_existing_record_id) }

          it_behaves_like 'returning response status', :not_found
        end

        context 'when the registry belongs to another group' do
          let(:other_group) { create(:group) }
          let(:maven_registry) { create(:virtual_registries_packages_maven_registry, group: other_group) }

          it_behaves_like 'returning response status', :not_found
        end
      end
    end
  end

  describe 'PATCH #update' do
    let_it_be(:maven_registry) { create(:virtual_registries_packages_maven_registry, group:) }

    let(:params) { { maven_registry: { name: 'test registry', description: 'test description' } } }

    subject(:update_request) do
      patch group_virtual_registries_maven_registry_path(group, maven_registry), params: params
    end

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is guest user' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is maintainer' do
        before_all do
          group.add_maintainer(user)
        end

        it 'redirects to show with success message' do
          expect(update_request).to redirect_to(group_virtual_registries_maven_registry_path(group, maven_registry))
          expect(flash[:notice]).to eq('Maven virtual registry was updated')
          expect(maven_registry.reload).to have_attributes(params[:maven_registry])
        end

        context 'with invalid parameters' do
          let(:params) { { maven_registry: { name: '' } } }

          it 'renders the edit page with errors' do
            update_request

            expect(response).to have_gitlab_http_status(:ok)
            expect(response.body).to have_css('h1', text: s_('VirtualRegistry|Edit registry'))
            expect(response.body).to have_css('#error_explanation li', text: I18n.t('errors.messages.blank'))
          end
        end

        context 'when the registry does not exist' do
          subject do
            patch group_virtual_registries_maven_registry_path(group, id: non_existing_record_id), params: params
          end

          it_behaves_like 'returning response status', :not_found
        end

        context 'when the registry belongs to another group' do
          let(:other_group) { create(:group) }
          let(:maven_registry) { create(:virtual_registries_packages_maven_registry, group: other_group) }

          it_behaves_like 'returning response status', :not_found
        end
      end
    end
  end

  describe 'DELETE #destroy' do
    let_it_be(:maven_registry) { create(:virtual_registries_packages_maven_registry, group:) }

    subject(:destroy_request) { delete group_virtual_registries_maven_registry_path(group, maven_registry) }

    it { is_expected.to have_request_urgency(:low) }

    context 'when user is not signed in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end

    context 'when user is signed in' do
      before do
        sign_in(user)
      end

      context 'when user is not a group member' do
        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is guest user' do
        before_all do
          group.add_guest(user)
        end

        it_behaves_like 'returning response status', :not_found
      end

      context 'when user is maintainer' do
        before_all do
          group.add_maintainer(user)
        end

        it 'redirects to registries_and_upstreams#index with success message' do
          expect(destroy_request).to redirect_to(group_virtual_registries_maven_registries_and_upstreams_path(group))
          expect(flash[:notice]).to eq('Maven virtual registry was deleted')
          expect { maven_registry.reset }.to raise_error(ActiveRecord::RecordNotFound)
        end

        context 'when deletion fails' do
          before do
            allow_next_found_instance_of(VirtualRegistries::Packages::Maven::Registry) do |instance|
              errors = ActiveModel::Errors.new(instance).tap { |e| e.add(:base, 'Cannot delete registry') }
              allow(instance).to receive_messages(
                destroy: false,
                errors: errors
              )
            end
          end

          it 'does not delete the maven registry and renders edit page with error message' do
            expect { destroy_request }.not_to change { VirtualRegistries::Packages::Maven::Registry.count }
            expect(flash[:alert]).to eq('Cannot delete registry')
            expect(response.body).to have_css('h1', text: s_('VirtualRegistry|Edit registry'))
          end
        end

        context 'when the registry does not exist' do
          subject { delete group_virtual_registries_maven_registry_path(group, id: non_existing_record_id) }

          it_behaves_like 'returning response status', :not_found
        end

        context 'when the registry belongs to another group' do
          let(:other_group) { create(:group) }
          let(:maven_registry) { create(:virtual_registries_packages_maven_registry, group: other_group) }

          it_behaves_like 'returning response status', :not_found
        end
      end
    end
  end
end
