# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Geo::ModelLinks, feature_category: :geo_replication do
  let(:url_helpers) { Gitlab::Routing.url_helpers }
  let(:current_user) { build_stubbed(:admin) }

  describe '#links' do
    subject(:links) { described_class.new(model, current_user: current_user).links }

    context 'when Geo is enabled' do
      let_it_be(:geo_node) { create(:geo_node) }

      context 'with a project' do
        let_it_be(:model) { create(:project) }

        it 'returns the view, documentation and troubleshooting links' do
          expect(links).to eq([
            { type: 'view_model', text: s_('Geo|View project'), link: url_helpers.admin_project_url(model) },
            {
              type: 'model_docs',
              text: s_('Geo|Projects documentation'),
              link: url_helpers.help_page_url('user/project/_index.md')
            },
            {
              type: 'troubleshooting',
              text: s_('Geo|View troubleshooting docs'),
              link: url_helpers.help_page_url('administration/geo/replication/troubleshooting/common.md')
            }
          ])
        end
      end

      context 'with a model that has no view or documentation link' do
        let(:model) { build_stubbed(:label) }

        it 'returns only the troubleshooting link' do
          expect(links.pluck(:type)).to eq(['troubleshooting'])
        end
      end

      context 'when building the view link raises an error' do
        let_it_be(:model) { create(:project) }

        where(:error) do
          [
            [ActionController::UrlGenerationError.new('No route matches')],
            [NotImplementedError.new('No URL builder defined')]
          ]
        end

        with_them do
          before do
            allow(url_helpers).to receive(:admin_project_url).and_raise(error)
          end

          it 'returns the other links and reports the error' do
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(error, model_class: 'Project', model_id: model.id)

            expect(links.pluck(:type)).to eq(%w[model_docs troubleshooting])
          end
        end
      end
    end

    context 'with a nil model' do
      let(:troubleshooting) do
        {
          type: 'troubleshooting',
          text: s_('Geo|View troubleshooting docs'),
          link: url_helpers.help_page_url('administration/geo/replication/troubleshooting/common.md')
        }
      end

      context 'when Geo is enabled' do
        before_all { create(:geo_node) }

        it 'returns only the troubleshooting link' do
          expect(described_class.new(nil, current_user: current_user).links).to eq([troubleshooting])
        end

        it 'returns the troubleshooting link as a path with only_path: true' do
          expect(described_class.new(nil, current_user: current_user, only_path: true).links).to eq(
            [troubleshooting.merge(link: '/help/administration/geo/replication/troubleshooting/common.md')]
          )
        end
      end

      context 'when Geo is disabled' do
        it 'returns no links' do
          expect(described_class.new(nil, current_user: current_user).links).to eq([])
        end
      end
    end

    context 'with only_path: true' do
      subject(:links) { described_class.new(model, current_user: current_user, only_path: true).links }

      let_it_be(:model) { create(:project) }

      it 'returns paths for the links of this instance' do
        expect(links.pluck(:link)).to eq([
          "/admin/projects/#{model.full_path}",
          '/help/user/project/_index.md'
        ])
      end

      it 'keeps the query string' do
        allow(url_helpers).to receive(:admin_project_url).and_return("#{Gitlab.config.gitlab.base_url}/p?diff_id=23")

        expect(links.first[:link]).to eq('/p?diff_id=23')
      end

      it 'keeps the fragment' do
        allow(url_helpers).to receive(:admin_project_url).and_return("#{Gitlab.config.gitlab.base_url}/p#note_1")

        expect(links.first[:link]).to eq('/p#note_1')
      end

      it 'keeps the relative URL root' do
        allow(url_helpers).to receive(:admin_project_url).and_return("#{Gitlab.config.gitlab.base_url}/gitlab/p")

        expect(links.first[:link]).to eq('/gitlab/p')
      end

      it 'leaves URLs on other hosts unchanged' do
        allow(url_helpers).to receive(:admin_project_url).and_return('https://other.example.com/p')

        expect(links.first[:link]).to eq('https://other.example.com/p')
      end

      it 'leaves URLs on a host that only starts with the base URL unchanged' do
        url = "#{Gitlab.config.gitlab.base_url}.example.com/p"
        allow(url_helpers).to receive(:admin_project_url).and_return(url)

        expect(links.first[:link]).to eq(url)
      end
    end

    context 'when Geo is disabled' do
      let_it_be(:model) { create(:project) }

      it 'does not return the troubleshooting link' do
        expect(links.pluck(:type)).to eq(%w[view_model model_docs])
      end
    end
  end

  describe 'view_model link' do
    using RSpec::Parameterized::TableSyntax

    subject(:view_model_link) do
      described_class.new(model, current_user: current_user).links.find { |link| link[:type] == 'view_model' }
    end

    # rubocop:disable Layout/LineLength -- an aligned parameterized table reads best on one line per case
    context 'with a record that has an owner' do
      where(:factory, :text, :url) do
        :design_management_repository  | s_('Geo|View project')              | lazy { url_helpers.admin_project_url(model.project) }
        :snippet_repository            | s_('Geo|View snippet')              | lazy { url_helpers.project_snippet_url(model.snippet.project, model.snippet) }
        :project_wiki_repository       | s_('Geo|View wiki')                 | lazy { url_helpers.project_wiki_url(model.project, 'home') }
        :group_wiki_repository         | s_('Geo|View wiki')                 | lazy { url_helpers.group_wiki_url(model.group, 'home') }
        :external_merge_request_diff   | s_('Geo|View merge request')        | lazy { url_helpers.diffs_project_merge_request_url(model.project, model.merge_request, diff_id: model.id) }
        :ee_ci_job_artifact            | s_('Geo|View job')                  | lazy { url_helpers.project_job_url(model.project, model.job) }
        :supply_chain_attestation      | s_('Geo|View job')                  | lazy { url_helpers.project_job_url(model.project, model.build) }
        :ci_pipeline_artifact          | s_('Geo|View pipeline')             | lazy { url_helpers.project_pipeline_url(model.project, model.pipeline) }
        :ci_secure_file                | s_('Geo|View CI/CD settings')       | lazy { url_helpers.project_settings_ci_cd_url(model.project) }
        :pages_deployment              | s_('Geo|View Pages settings')       | lazy { url_helpers.project_pages_url(model.project) }
        :terraform_state_version       | s_('Geo|View Terraform states')     | lazy { url_helpers.project_terraform_index_url(model.project) }
        :package_file                  | s_('Geo|View package')              | lazy { url_helpers.project_package_url(model.package.project, model.package) }
        :nuget_symbol                  | s_('Geo|View package')              | lazy { url_helpers.project_package_url(model.project, model.package) }
        :helm_metadata_cache           | s_('Geo|View package registry')     | lazy { url_helpers.project_packages_url(model.project) }
        :debian_project_component_file | s_('Geo|View package registry')     | lazy { url_helpers.project_packages_url(model.project) }
        :container_repository          | s_('Geo|View container repository') | lazy { url_helpers.project_container_registry_url(model.project, model) }
        :dependency_proxy_blob         | s_('Geo|View dependency proxy')     | lazy { url_helpers.group_dependency_proxy_url(model.group) }
        :dependency_proxy_manifest     | s_('Geo|View dependency proxy')     | lazy { url_helpers.group_dependency_proxy_url(model.group) }
      end

      with_them do
        let(:model) { create(factory) } # rubocop:disable Rails/SaveBang -- this is creating a factory, not a record

        it 'links to the page of the owner' do
          expect(view_model_link).to eq(type: 'view_model', text: text, link: url)
        end
      end
    end

    context 'with an upload' do
      where(:factory, :text, :url) do
        :upload                                   | s_('Geo|View project')      | lazy { url_helpers.admin_project_url(owner) }
        :geo_project_upload                       | s_('Geo|View project')      | lazy { url_helpers.admin_project_url(owner) }
        :geo_group_upload                         | s_('Geo|View group')        | lazy { url_helpers.admin_group_url(owner) }
        :geo_user_upload                          | s_('Geo|View user')         | lazy { url_helpers.admin_user_url(owner) }
        :geo_abuse_report_upload                  | s_('Geo|View abuse report') | lazy { url_helpers.admin_abuse_report_url(owner) }
        :geo_project_topic_upload                 | s_('Geo|View topic')        | lazy { url_helpers.edit_admin_topic_url(owner) }
        :geo_appearance_upload                    | s_('Geo|View appearance')   | lazy { url_helpers.admin_application_settings_appearances_url }
        :geo_personal_snippet_upload              | s_('Geo|View snippet')      | lazy { url_helpers.snippet_url(owner) }
        :geo_issuable_metric_image_upload         | s_('Geo|View issue')        | lazy { Gitlab::UrlBuilder.build(owner.issue) }
        :geo_design_management_action_upload      | s_('Geo|View design')       | lazy { url_helpers.designs_project_issue_url(owner.design.project, owner.design.issue, vueroute: owner.design.filename, version: owner.version_id) }
        :geo_alert_management_metric_image_upload | s_('Geo|View alert')        | lazy { url_helpers.details_project_alert_management_url(owner.project, owner.alert.iid) }
      end

      with_them do
        let(:model) { create(factory) } # rubocop:disable Rails/SaveBang -- this is creating a factory, not a record
        let(:owner) { model.model }

        it 'links to the page of the record the file is attached to' do
          expect(view_model_link).to eq(type: 'view_model', text: text, link: url)
        end
      end
    end
    # rubocop:enable Layout/LineLength

    context 'with an upload of an organization' do
      let_it_be(:model) { create(:geo_organization_detail_upload) }

      context 'when organization pages are enabled' do
        before do
          stub_organization_release(org_pages: true)
        end

        it 'links to the page of the organization' do
          expect(view_model_link).to eq(
            type: 'view_model',
            text: s_('Geo|View organization'),
            link: url_helpers.organization_url(model.model.organization.path)
          )
        end
      end

      context 'when organization pages are disabled' do
        before do
          stub_organization_release(org_pages: false)
        end

        it 'returns no link without reporting an error' do
          expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

          expect(view_model_link).to be_nil
        end

        it 'checks the flag for the current user' do
          view_model_link

          expect(::Organizations::Release).to have_received(:enabled?).with(:org_pages, current_user)
        end
      end
    end

    context 'with an upload of a design that was archived after the upload' do
      let_it_be(:action) { create(:design_action) }
      let_it_be(:model) { create(:geo_design_management_action_upload, parent_model: action) }

      before_all do
        create(:design_version, issue: action.design.issue, deleted_designs: [action.design])
      end

      it "links to the design at the upload's version" do
        design = action.design

        expect(design).to be_deleted
        expect(view_model_link).to eq(
          type: 'view_model',
          text: s_('Geo|View design'),
          link: url_helpers.designs_project_issue_url(
            design.project, design.issue, vueroute: design.filename, version: action.version_id
          )
        )
      end
    end

    context 'with an upload of an achievement' do
      let_it_be(:group) { create(:group) }
      let_it_be(:model) { create(:geo_achievement_upload, parent_model: create(:achievement, namespace: group)) }

      it 'links to the Admin Area page of its group' do
        expect(view_model_link).to eq(
          type: 'view_model', text: s_('Geo|View group'), link: url_helpers.admin_group_url(group)
        )
      end
    end

    context 'with a supply chain attestation without a job' do
      let_it_be(:model) { create(:supply_chain_attestation, build: nil, project: create(:project)) }

      it 'links to the Admin Area page of the project' do
        expect(view_model_link).to eq(
          type: 'view_model', text: s_('Geo|View project'), link: url_helpers.admin_project_url(model.project)
        )
      end
    end

    context 'with a wiki repository of a project in a subgroup' do
      let_it_be(:model) { create(:project_wiki_repository, project: create(:project, :in_subgroup)) }

      it 'links to the home page of the wiki' do
        expect(view_model_link).to eq(
          type: 'view_model', text: s_('Geo|View wiki'), link: url_helpers.project_wiki_url(model.project, 'home')
        )
      end
    end

    context 'with a wiki repository' do
      where(:factory, :container) do
        :project_wiki_repository | :project
        :group_wiki_repository   | :group
      end

      with_them do
        # Reloaded because the factories memoize the container's wiki, which would skip the owner lookup
        let(:model) { create(factory).reload } # rubocop:disable Rails/SaveBang -- creates a factory, not a record

        it 'does not look up the owner of the wiki' do
          expect(model.public_send(container)).not_to receive(:first_owner)

          view_model_link
        end
      end
    end

    context 'with a merge request diff that is not a version of the merge request' do
      where(:model) do
        [
          [ref(:merge_head_diff)],
          [ref(:empty_diff)]
        ]
      end

      let(:merge_head_diff) { create(:external_merge_request_diff, :merge_head) }
      let(:empty_diff) { create(:external_merge_request_diff, state: :empty) }

      with_them do
        it 'links to the diffs of the merge request' do
          expect(view_model_link).to eq(
            type: 'view_model',
            text: s_('Geo|View merge request'),
            link: url_helpers.diffs_project_merge_request_url(model.project, model.merge_request)
          )
        end
      end
    end

    context 'with a record whose owner no longer exists' do
      where(:model) do
        [
          [ref(:design_repository_without_project)],
          [ref(:job_artifact_without_job)],
          [ref(:project_wiki_repository_without_project)],
          [ref(:group_wiki_repository_without_group)],
          [ref(:merge_request_diff_without_merge_request)],
          [ref(:upload_without_owner)],
          [ref(:achievement_upload_without_group)]
        ]
      end

      let(:design_repository_without_project) { build_stubbed(:design_management_repository, project: nil) }
      let(:job_artifact_without_job) { build_stubbed(:ee_ci_job_artifact, job: nil) }
      let(:project_wiki_repository_without_project) { build_stubbed(:project_wiki_repository, project: nil) }
      let(:group_wiki_repository_without_group) { build_stubbed(:group_wiki_repository, group: nil) }
      let(:merge_request_diff_without_merge_request) { build_stubbed(:external_merge_request_diff, merge_request: nil) }
      let(:upload_without_owner) { build_stubbed(:upload, model: nil, path: 'uploads/file.png') }
      let(:achievement_upload_without_group) do
        build_stubbed(:upload, model: build_stubbed(:achievement, namespace: nil))
      end

      with_them do
        it 'returns no link without reporting an error' do
          expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

          expect(view_model_link).to be_nil
        end
      end
    end

    context 'with an LFS object' do
      let_it_be(:model) { create(:lfs_object) }

      it { is_expected.to be_nil }
    end

    context 'with a GitLab Duo session file' do
      let(:model) { build_stubbed(:duo_workflows_session_file) }

      it { is_expected.to be_nil }
    end

    context 'with an upload of an export file or a vulnerability remediation' do
      where(:factory) do
        %i[
          geo_import_export_upload_upload
          geo_bulk_import_export_upload_upload
          geo_project_import_export_relation_export_upload_upload
          geo_user_permission_export_upload_upload
          geo_vulnerability_export_upload
          geo_vulnerability_export_part_upload
          geo_vulnerability_archive_export_upload
          geo_dependency_list_export_upload
          geo_dependency_list_export_part_upload
          geo_vulnerability_remediation_upload
        ]
      end

      with_them do
        let!(:model) { create(factory) } # rubocop:disable Rails/SaveBang -- this is creating a factory, not a record

        it 'returns no link without reporting an error' do
          expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

          expect(view_model_link).to be_nil
        end
      end
    end
  end

  describe 'model_docs link' do
    using RSpec::Parameterized::TableSyntax

    subject(:model_docs_link) do
      described_class.new(model, current_user: current_user).links.find { |link| link[:type] == 'model_docs' }
    end

    # rubocop:disable Layout/LineLength -- an aligned parameterized table reads best on one line per case
    context 'with a record whose feature has a documentation page' do
      where(:factory, :text, :url) do
        :project                         | s_('Geo|Projects documentation')           | lazy { url_helpers.help_page_url('user/project/_index.md') }
        :snippet_repository              | s_('Geo|Snippets documentation')           | lazy { url_helpers.help_page_url('user/snippets.md') }
        :project_wiki_repository         | s_('Geo|Project wikis documentation')      | lazy { url_helpers.help_page_url('user/project/wiki/_index.md') }
        :group_wiki_repository           | s_('Geo|Group wikis documentation')        | lazy { url_helpers.help_page_url('user/project/wiki/group.md') }
        :design_management_repository    | s_('Geo|Design management documentation')  | lazy { url_helpers.help_page_url('user/project/issues/design_management.md') }
        :external_merge_request_diff     | s_('Geo|Merge request diffs documentation') | lazy { url_helpers.help_page_url('user/project/merge_requests/versions.md') }
        :lfs_object                      | s_('Geo|Git LFS documentation')            | lazy { url_helpers.help_page_url('topics/git/lfs/_index.md') }
        :ee_ci_job_artifact              | s_('Geo|Job artifacts documentation')      | lazy { url_helpers.help_page_url('ci/jobs/job_artifacts.md') }
        :supply_chain_attestation        | s_('Geo|SLSA documentation')               | lazy { url_helpers.help_page_url('ci/pipeline_security/slsa/_index.md') }
        :ci_secure_file                  | s_('Geo|Secure files documentation')       | lazy { url_helpers.help_page_url('ci/secure_files/_index.md') }
        :pages_deployment                | s_('Geo|Pages documentation')              | lazy { url_helpers.help_page_url('user/project/pages/_index.md') }
        :terraform_state_version         | s_('Geo|Terraform state documentation')    | lazy { url_helpers.help_page_url('user/infrastructure/iac/terraform_state.md') }
        :package_file                    | s_('Geo|Package registry documentation')   | lazy { url_helpers.help_page_url('user/packages/package_registry/_index.md') }
        :nuget_symbol                    | s_('Geo|NuGet packages documentation')     | lazy { url_helpers.help_page_url('user/packages/nuget_repository/_index.md', anchor: 'symbol-packages') }
        :helm_metadata_cache             | s_('Geo|Helm charts documentation')        | lazy { url_helpers.help_page_url('user/packages/helm_repository/_index.md') }
        :debian_project_component_file   | s_('Geo|Debian packages documentation')    | lazy { url_helpers.help_page_url('user/packages/debian_repository/_index.md') }
        :container_repository            | s_('Geo|Container registry documentation') | lazy { url_helpers.help_page_url('user/packages/container_registry/_index.md') }
        :dependency_proxy_blob           | s_('Geo|Dependency proxy documentation')   | lazy { url_helpers.help_page_url('user/packages/dependency_proxy/_index.md') }
        :dependency_proxy_manifest       | s_('Geo|Dependency proxy documentation')   | lazy { url_helpers.help_page_url('user/packages/dependency_proxy/_index.md') }
        :duo_workflows_session_file      | s_('Geo|GitLab Duo Chat attachments documentation') | lazy { url_helpers.help_page_url('user/gitlab_duo_chat/agentic_chat.md', anchor: 'attach-images') }
        :upload                          | s_('Geo|Uploads documentation')            | lazy { url_helpers.help_page_url('administration/uploads.md') }
        :geo_project_upload              | s_('Geo|Uploads documentation')            | lazy { url_helpers.help_page_url('administration/uploads.md') }
        :geo_vulnerability_export_upload | s_('Geo|Uploads documentation')            | lazy { url_helpers.help_page_url('administration/uploads.md') }
      end

      with_them do
        let(:model) { build_stubbed(factory) }

        it 'links to the documentation of the feature' do
          expect(model_docs_link).to eq(type: 'model_docs', text: text, link: url)
        end
      end
    end
    # rubocop:enable Layout/LineLength

    context 'with a record of each replicated model' do
      where(:model_name) { (Gitlab::Geo::REPLICATOR_CLASSES.map(&:model) - [Ci::PipelineArtifact]).map(&:name) }

      with_them do
        let(:model) { model_name.constantize.new }

        it 'links to the documentation of the feature' do
          expect(model_docs_link).to include(type: 'model_docs')
        end
      end
    end

    context 'with a pipeline artifact' do
      let(:model) { build_stubbed(:ci_pipeline_artifact) }

      it { is_expected.to be_nil }
    end
  end
end
