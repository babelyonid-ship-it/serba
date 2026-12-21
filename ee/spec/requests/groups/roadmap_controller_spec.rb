# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::RoadmapController, feature_category: :portfolio_management do
  let(:user) { create(:user) }
  let(:group) { create(:group, :public) }

  before do
    stub_licensed_features(epics: true)
  end

  describe 'GET /groups/*namespace_id/-/roadmap' do
    let(:layout) { 'WEEKS' }

    context 'as a guest' do
      it 'renders without persisting layout' do
        expect do
          get group_roadmap_path(group, layout: layout)
        end.not_to change { user.reload.roadmap_layout }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when logged in' do
      before do
        allow(Users::UpdateService).to receive(:new).and_call_original
        group.add_maintainer(user)
        login_as user
      end

      context 'when not specifying layout' do
        it 'renders without persisting layout' do
          expect(Users::UpdateService).not_to receive(:new).with(user, user: user, roadmap_layout: a_kind_of(String))
          expect do
            get group_roadmap_path(group)
          end.not_to change { user.reload.roadmap_layout }

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when specifying invalid layout' do
        it 'renders without persisting layout' do
          expect(Users::UpdateService).not_to receive(:new).with(user, user: user, roadmap_layout: a_kind_of(String))
          get group_roadmap_path(group, layout: 'FOO')

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when specifying layout' do
        it 'persists roadmap_layout if different than current layout' do
          expect(Users::UpdateService).to receive(:new).with(user, user: user, roadmap_layout: layout.downcase).once.and_call_original

          expect do
            get group_roadmap_path(group, layout: layout)
          end.to change { user.reload.roadmap_layout }.to(layout.downcase)

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when specifying state' do
        it 'persists state to user preferences' do
          expect do
            get group_roadmap_path(group, state: 'opened')
          end.to change { user.user_preference.roadmap_epics_state }.to(Epic.available_states['opened'])

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end

  describe 'GET /groups/*namespace_id/-/roadmap access and sorting' do
    let(:private_group) { create(:group, :private) }

    context 'when the user is signed in' do
      before do
        sign_in(user)
      end

      context 'when the user has access to the group' do
        before do
          private_group.add_developer(user)
        end

        context 'when epics feature is disabled' do
          before do
            stub_licensed_features(epics: false)
          end

          it 'returns 404 status' do
            get group_roadmap_path(private_group)

            expect(response).to have_gitlab_http_status(:not_found)
          end
        end

        context 'when epics feature is enabled' do
          it 'returns 200 status' do
            get group_roadmap_path(private_group)

            expect(response).to have_gitlab_http_status(:ok)
          end

          context 'when roadmaps_sort is nil' do
            it 'stores roadmaps sorting param in user preference', :aggregate_failures do
              get group_roadmap_path(private_group, sort: 'start_date_asc')

              expect(response).to have_gitlab_http_status(:ok)
              expect(user.reload.user_preference.roadmaps_sort).to eq('start_date_asc')
            end

            it 'defaults to sort_value_start_date_soon', :aggregate_failures do
              user.user_preference.update!(roadmaps_sort: nil)

              get group_roadmap_path(private_group)

              expect(response).to have_gitlab_http_status(:ok)
              expect(response.body).to have_css('#js-roadmap[data-sorted-by="start_date_asc"]')
            end
          end

          context 'when roadmaps_sort is present' do
            it 'update roadmaps_sort with current value', :aggregate_failures do
              user.user_preference.update!(roadmaps_sort: 'created_desc')

              get group_roadmap_path(private_group, sort: 'start_date_asc')

              expect(user.reload.user_preference.roadmaps_sort).to eq('start_date_asc')
              expect(response).to have_gitlab_http_status(:ok)
            end
          end
        end
      end

      context 'when the user does not have access to the group' do
        it 'returns 404 status' do
          get group_roadmap_path(private_group)

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when user is not signed in' do
      context 'when anonymous users do not have access to the group' do
        it 'redirects to login page' do
          get group_roadmap_path(private_group)

          expect(response).to redirect_to(new_user_session_path)
        end
      end

      context 'when anonymous users have access to the group' do
        it 'stores epics sorting param in a cookie', :aggregate_failures do
          get group_roadmap_path(group, sort: 'start_date_asc')

          expect(cookies['roadmap_sort']).to eq('start_date_asc')
          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end
end
