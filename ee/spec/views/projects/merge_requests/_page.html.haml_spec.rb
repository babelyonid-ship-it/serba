# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'projects/merge_requests/_page.html.haml', feature_category: :vulnerability_management do
  let_it_be(:user) { build_stubbed(:user) }
  let_it_be(:project) { build_stubbed(:project) }
  let_it_be(:merge_request) do
    build_stubbed(:merge_request, source_project: project, target_project: project)
  end

  let_it_be(:issuable_sidebar) do
    MergeRequestSerializer
      .new(current_user: user, project: project)
      .represent(merge_request, serializer: 'sidebar')
  end

  before do
    assign(:issuable_sidebar, issuable_sidebar)
    assign(:project, project)
    assign(:merge_request, merge_request)
    assign(:noteable, merge_request)

    allow(view).to receive_messages(current_user: user, can?: false, rapid_diffs_presenter: nil,
      sticky_header_data: nil)
    allow_next_instance_of(RapidDiffs::MergeRequestAppComponent) do |component|
      allow(component).to receive(:render_in).and_return('')
    end
    allow_next_instance_of(::Llm::GenerateCommitMessageService) do |service|
      allow(service).to receive(:valid?).and_return(false)
    end

    stub_template 'projects/merge_requests/_mr_title.html.haml' => ''
    stub_template 'projects/merge_requests/_mr_box.html.haml' => ''
  end

  def widget_data(key, value)
    "window.gl.mrWidgetData.#{key} = '#{value}';"
  end

  describe 'security widget data' do
    it 'sets the dismissal descriptions' do
      fixture = fixture_file('vulnerabilities/dismissal_descriptions.json', dir: 'ee')
      descriptions = Gitlab::Json::SafeParser.parse(fixture).to_json

      render

      expect(rendered).to include(widget_data('dismissal_descriptions', escape_javascript(descriptions)))
    end

    it 'sets the commit path template' do
      render

      expect(rendered).to include(widget_data('commit_path_template', "/#{project.full_path}/-/commit/$COMMIT_SHA"))
    end

    context 'with a Jira integration' do
      before do
        allow(project).to receive(:jira_integration)
          .and_return(build_stubbed(:jira_integration, project: project, customize_jira_issue_enabled: true))
      end

      it 'sets whether Jira issues can be customized' do
        render

        expect(rendered).to include(widget_data('customize_jira_issue_enabled', 'true'))
      end
    end
  end
end
