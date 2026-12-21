# frozen_string_literal: true

require "spec_helper"

RSpec.describe WorkItemsHelper, feature_category: :team_planning do
  include Devise::Test::ControllerHelpers

  describe '#work_item_views_only_data' do
    before do
      allow(helper).to receive(:generate_feed_token).with(:atom).and_return('atom-feed-token')
      allow(helper).to receive(:generate_feed_token).with(:ics).and_return('ics-feed-token')
    end

    describe 'with group context' do
      let_it_be(:group) { build(:group) }

      before do
        allow(helper).to receive_messages(can?: true)
      end

      it 'returns minimal server data' do
        expect(helper.work_item_views_only_data(group)).to include(
          {
            full_path: group.full_path,
            default_branch: nil,
            router_path: group_work_items_path(group)
          }
        )
      end
    end

    describe 'with project context' do
      let_it_be(:project) { build(:project) }

      before do
        allow(helper).to receive_messages(
          can?: true,
          safe_params: ActionController::Parameters.new(
            namespace_id: project.namespace.to_param,
            project_id: project.to_param
          ).permit!)
      end

      it 'returns minimal server data' do
        expect(helper.work_item_views_only_data(project)).to include(
          {
            full_path: project.full_path,
            default_branch: project.default_branch_or_main,
            router_path: project_work_items_path(project)
          }
        )
      end

      it 'does not include properties provided by GraphQL' do
        data = helper.work_item_views_only_data(project)
        # These are now provided by GraphQL metadata provider, not server
        expect(data).not_to have_key(:can_create_label)
        expect(data).not_to have_key(:can_create_projects)
        expect(data).not_to have_key(:labels_manage_path)
        expect(data).not_to have_key(:register_path)
        expect(data).not_to have_key(:sign_in_path)
        expect(data).not_to have_key(:new_comment_template_paths)
        expect(data).not_to have_key(:report_abuse_path)
        expect(data).not_to have_key(:new_project_path)
        expect(data).not_to have_key(:project_namespace_full_path)
        expect(data).not_to have_key(:initial_sort)
        expect(data).not_to have_key(:is_signed_in)
        expect(data).not_to have_key(:is_issue_repositioning_disabled)
        expect(data).not_to have_key(:time_tracking_limit_to_hours)
        expect(data).not_to have_key(:can_read_crm_organization)
        expect(data).not_to have_key(:can_read_crm_contact)
        expect(data).not_to have_key(:has_projects)
      end
    end
  end

  describe '#add_work_item_show_breadcrumb' do
    subject(:add_work_item_show_breadcrumb) { helper.add_work_item_show_breadcrumb(resource_parent, work_item.iid) }

    context 'on a group' do
      let_it_be(:resource_parent) { build_stubbed(:group) }
      let_it_be(:work_item) { build(:work_item, namespace: resource_parent) }

      it 'adds the correct breadcrumb' do
        expect(helper).to receive(:add_to_breadcrumbs).with('Issues', issues_group_path(resource_parent))

        add_work_item_show_breadcrumb
      end
    end

    context 'on a project' do
      let_it_be(:resource_parent) { build_stubbed(:project) }
      let_it_be(:work_item) { build(:work_item, namespace: resource_parent.namespace) }

      it 'adds the correct breadcrumb' do
        expect(helper).to receive(:add_to_breadcrumbs).with('Issues', project_issues_path(resource_parent))

        add_work_item_show_breadcrumb
      end
    end
  end

  describe '#work_item_path' do
    context 'with project-level work item' do
      let_it_be(:project) { build_stubbed(:project) }
      let_it_be(:work_item) { build_stubbed(:work_item, project: project, iid: 123) }

      before do
        allow(work_item).to receive(:use_work_item_url?).and_return(false)
      end

      it 'delegates to Gitlab::UrlBuilder and returns the path' do
        expect(Gitlab::UrlBuilder).to receive(:build).with(work_item, only_path: true).and_call_original

        result = helper.work_item_path(work_item)

        expect(result).to eq(project_issue_path(project, work_item))
      end

      it 'passes options through to Gitlab::UrlBuilder' do
        expect(Gitlab::UrlBuilder).to receive(:build)
          .with(work_item, only_path: true, anchor: 'note_456').and_call_original

        result = helper.work_item_path(work_item, anchor: 'note_456')

        expect(result).to eq(project_issue_path(project, work_item, anchor: 'note_456'))
      end
    end
  end

  describe '#work_item_reference' do
    context 'with project-level work item' do
      let_it_be(:project) { build_stubbed(:project) }
      let_it_be(:work_item) { build_stubbed(:work_item, project: project, iid: 123) }

      it 'delegates to work_item.to_reference with full: true and returns the result' do
        expect(work_item).to receive(:to_reference).with(full: true).and_return('Foo / Bar #123')

        result = helper.work_item_reference(work_item)

        expect(result).to eq('Foo / Bar #123')
      end
    end
  end
end
