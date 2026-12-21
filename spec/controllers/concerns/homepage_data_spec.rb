# frozen_string_literal: true

require 'spec_helper'

RSpec.describe HomepageData, feature_category: :notifications do
  let(:user) { create(:user) }
  let(:controller_class) do
    Class.new do
      include HomepageData
      include MergeRequestsHelper
      include Rails.application.routes.url_helpers
    end
  end

  let(:controller) { controller_class.new }
  let(:helpers_class) do
    Class.new do
      include ApplicationHelper
      include Users::CalloutsHelper
    end
  end

  let(:helpers_proxy) { instance_double(helpers_class, show_use_gitlab_locally_homepage_widget?: true) }

  before do
    allow(controller).to receive_messages(current_user: user, can?: true)
    allow(controller).to receive(:helpers).and_return(helpers_proxy)

    # Mock the routing helper methods that the concern uses
    allow(controller).to receive_messages(activity_dashboard_path: '/activity')
  end

  describe '#homepage_app_data' do
    subject(:homepage_data) { controller.send(:homepage_app_data, user) }

    context 'when user has a recent push event' do
      let(:project) { build(:project) }
      let(:push_event) do
        create(:push_event, project: project, author: user).tap do |event|
          # Create a push event payload with the ref information
          create(:push_event_payload, event: event, ref: 'refs/heads/feature-branch')
        end
      end

      before do
        project.add_developer(user)
        allow(user).to receive(:recent_push).and_return(push_event)
      end

      context 'when push event should show widget' do
        before do
          allow(helpers_proxy).to receive(:show_last_push_widget?).with(push_event).and_return(true)
          allow(controller).to receive(:create_mr_button_from_event?).with(push_event).and_return(true)
          allow(controller).to receive(:create_mr_path_from_push_event).with(push_event).and_return('/test/path')
        end

        it 'includes last push widget data' do
          event_data = Gitlab::Json::SafeParser.parse(homepage_data[:last_push_event])
          expect(event_data["show_widget"]).to be(true)
          expect(event_data["create_mr_path"]).to eq('/test/path')
        end

        it 'includes event data as JSON' do
          event_data = Gitlab::Json::SafeParser.parse(homepage_data[:last_push_event])
          expect(event_data['ref_name']).to eq(push_event.ref_name)
          expect(event_data['project']['web_url']).to eq(project.web_url)
          expect(event_data['id']).to eq(push_event.id)
        end
      end

      context 'when push event should not show widget' do
        before do
          allow(helpers_proxy).to receive(:show_last_push_widget?).with(push_event).and_return(false)
          allow(controller).to receive(:create_mr_button_from_event?).with(push_event).and_return(true)
          allow(controller).to receive(:create_mr_path_from_push_event).with(push_event).and_return('/test/path')
        end

        it 'does not include last push widget data' do
          event_data = Gitlab::Json::SafeParser.parse(homepage_data[:last_push_event])
          expect(event_data['id']).to eq(push_event.id)
          expect(event_data["show_widget"]).to be(false)
          expect(event_data["create_mr_path"]).to eq('/test/path')
        end
      end

      context 'when create MR button should not be shown' do
        before do
          allow(helpers_proxy).to receive(:show_last_push_widget?).with(push_event).and_return(true)
          allow(controller).to receive(:create_mr_button_from_event?).with(push_event).and_return(false)
        end

        it 'shows widget but not create MR button' do
          event_data = Gitlab::Json::SafeParser.parse(homepage_data[:last_push_event])
          expect(event_data['id']).to eq(push_event.id)
          expect(event_data["show_widget"]).to be(true)
          expect(event_data["create_mr_path"]).to eq('')
        end
      end
    end

    context 'with organization isolation', :use_clean_rails_memory_store_caching do
      let_it_be_with_reload(:organization) { create(:organization) }
      let_it_be(:other_organization) { create(:organization) }
      let_it_be(:org_user) { create(:user, organization: organization) }
      let_it_be(:project) { create(:project, organization: organization, developers: org_user) }
      let_it_be(:other_project) { create(:project, organization: other_organization, developers: org_user) }

      let(:user) { org_user }
      let(:current_organization) { organization }
      let(:push_project) { project }
      let(:push_event) { create(:push_event, project: push_project, author: user) }

      subject(:last_push_event_id) do
        data = homepage_data[:last_push_event]
        Gitlab::Json::SafeParser.parse(data)['id'] if data
      end

      before do
        create(:push_event_payload, event: push_event, ref: 'refs/heads/feature-branch')
        Users::LastPushEventService.new(user).cache_last_push_event(push_event)

        allow(helpers_proxy).to receive(:show_last_push_widget?).and_return(true)
        allow(controller).to receive(:create_mr_button_from_event?).and_return(false)
      end

      context 'when the current organization is isolated' do
        include_context 'with an isolated current organization'

        it 'returns the push event of a project in the current organization' do
          expect(last_push_event_id).to eq(push_event.id)
        end

        context 'when the push event project belongs to another organization' do
          let(:push_project) { other_project }

          it 'drops the push event' do
            expect(last_push_event_id).to be_nil
          end
        end
      end

      context 'when the current organization is not isolated' do
        let(:push_project) { other_project }

        before do
          stub_current_data_context(organization: organization)
        end

        it 'returns the push event of a project in another organization' do
          expect(last_push_event_id).to eq(push_event.id)
        end
      end
    end

    context 'when user has no recent push event' do
      before do
        allow(user).to receive(:recent_push).and_return(nil)
      end

      it 'does not include last push widget data' do
        expect(homepage_data[:last_push_event]).to be_nil
      end

      it 'returns only the activity path and widget visibility' do
        expect(homepage_data).to eq(
          activity_path: '/activity',
          last_push_event: nil,
          show_use_gitlab_locally_widget: 'true'
        )
      end
    end

    context 'when the Use GitLab locally widget should not be shown' do
      before do
        allow(helpers_proxy).to receive(:show_use_gitlab_locally_homepage_widget?).and_return(false)
      end

      it 'passes false to the frontend' do
        expect(homepage_data[:show_use_gitlab_locally_widget]).to eq('false')
      end
    end
  end

  describe '#homepage_last_push_event' do
    context 'when user is nil' do
      it 'returns nil' do
        expect(controller.send(:homepage_last_push_event, nil)).to be_nil
      end
    end
  end
end
