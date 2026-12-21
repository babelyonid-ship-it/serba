# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProjectsHelper, feature_category: :source_code_management do
  include ProjectForksHelper
  include AfterNextHelpers

  let_it_be_with_reload(:project) { create(:project, :repository) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Exercises repository and membership lookups
  let_it_be_with_refind(:project_with_repo) { create(:project, :repository) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Exercises Gitaly calls and pipeline lookups
  let_it_be_with_reload(:user) { create(:user) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Creates memberships and updates user settings

  before do
    allow(helper).to receive(:current_user).and_return(user)
    helper.instance_variable_set(:@project, project)
  end

  describe '#project_incident_management_setting' do
    context 'when incident_management_setting exists' do
      let(:project_incident_management_setting) do
        create(:project_incident_management_setting, project: project) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Loaded through the project association
      end

      it 'return project_incident_management_setting' do
        expect(helper.project_incident_management_setting).to(
          eq(project_incident_management_setting)
        )
      end
    end

    context 'when incident_management_setting does not exist' do
      it 'builds incident_management_setting' do
        setting = helper.project_incident_management_setting

        expect(setting).not_to be_persisted
        expect(setting.create_issue).to be_falsey
        expect(setting.send_email).to be_falsey
        expect(setting.issue_template_key).to be_nil
      end
    end
  end

  describe '#error_tracking_setting_project_json' do
    context 'when error tracking setting does not exist' do
      it 'returns nil' do
        expect(helper.error_tracking_setting_project_json).to be_nil
      end
    end

    context 'when error tracking setting exists' do
      let_it_be(:error_tracking_setting) { create(:project_error_tracking_setting, project: project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Loaded through the project association

      context 'when api_url present' do
        let(:json) do
          {
            sentry_project_id: error_tracking_setting.sentry_project_id,
            name: error_tracking_setting.project_name,
            organization_name: error_tracking_setting.organization_name,
            organization_slug: error_tracking_setting.organization_slug,
            slug: error_tracking_setting.project_slug
          }.to_json
        end

        it 'returns error tracking json' do
          expect(helper.error_tracking_setting_project_json).to eq(json)
        end
      end

      context 'when api_url not present' do
        it 'returns nil' do
          project.error_tracking_setting.api_url = nil
          project.error_tracking_setting.enabled = false

          expect(helper.error_tracking_setting_project_json).to be_nil
        end
      end
    end
  end

  describe "can_change_visibility_level?" do
    it "returns false if there are no appropriate permissions" do
      allow(helper).to receive(:can?).and_return(false)

      expect(helper.can_change_visibility_level?(project, user)).to be_falsey
    end

    it "returns true if there are permissions" do
      allow(helper).to receive(:can?).and_return(true)

      expect(helper.can_change_visibility_level?(project, user)).to be_truthy
    end
  end

  describe '#can_disable_emails?' do
    it 'returns true for the project owner' do
      allow(helper).to receive(:can?).with(project.owner, :set_emails_disabled, project).and_return(true)

      expect(helper.can_disable_emails?(project, project.owner)).to be_truthy
    end

    it 'returns false for anyone else' do
      allow(helper).to receive(:can?).with(user, :set_emails_disabled, project).and_return(false)

      expect(helper.can_disable_emails?(project, user)).to be_falsey
    end

    it 'returns false if group emails disabled' do
      project = build_stubbed(:project, group: build_stubbed(:group))
      allow(project.group).to receive(:emails_disabled?).and_return(true)

      expect(helper.can_disable_emails?(project, project.owner)).to be_falsey
    end
  end

  describe '#emails_locked_by_ancestor' do
    let_it_be_with_reload(:parent_group) { create(:group) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates ancestor settings and memberships
    let_it_be_with_reload(:subgroup) { create(:group, parent: parent_group) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates subgroup settings in the hierarchy
    let_it_be_with_reload(:group_project) { create(:project, group: subgroup) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Checks permissions against group memberships

    subject(:lock_data) { helper.emails_locked_by_ancestor(group_project, user) }

    before_all do
      group_project.add_owner(user)
    end

    it 'returns nil while the groups send email notifications' do
      expect(lock_data).to be_nil
    end

    context 'when groups turned email notifications off' do
      before do
        parent_group.namespace_settings.update!(emails_enabled: false)
        subgroup.namespace_settings.update!(emails_enabled: false)
      end

      it 'names the highest group that turned them off' do
        expect(lock_data).to eq(fullName: parent_group.full_name, path: helper.group_path(parent_group))
      end

      context 'when the user can change the group setting' do
        before_all do
          parent_group.add_owner(user)
        end

        it 'links to the group settings' do
          expect(lock_data).to eq(
            fullName: parent_group.full_name,
            path: helper.edit_group_path(parent_group, anchor: 'js-permissions-settings')
          )
        end
      end

      context 'when the user cannot change the project setting' do
        let_it_be(:maintainer) { create(:user, maintainer_of: group_project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Persists the maintainer membership

        subject(:lock_data) { helper.emails_locked_by_ancestor(group_project, maintainer) }

        it { is_expected.to be_nil }
      end

      context 'when no group with the setting off is found' do
        before do
          allow(group_project.group.namespace_settings)
            .to receive(:highest_ancestor_with_emails_disabled).and_return(nil)
        end

        it { is_expected.to be_nil }
      end
    end

    context 'when only the subgroup turned email notifications off' do
      before do
        subgroup.namespace_settings.update!(emails_enabled: false)
      end

      it 'names the subgroup' do
        expect(lock_data).to eq(fullName: subgroup.full_name, path: helper.group_path(subgroup))
      end
    end

    context 'when the project is in a personal namespace' do
      let(:personal_project) { build_stubbed(:project, namespace: user.namespace) }

      it 'returns nil' do
        expect(helper.emails_locked_by_ancestor(personal_project, user)).to be_nil
      end
    end
  end

  describe '#can_set_diff_preview_in_email?' do
    before_all { project.add_maintainer(user) }

    it 'returns true for the project owner' do
      expect(helper.can_set_diff_preview_in_email?(project, project.owner)).to be_truthy
    end

    it 'returns false for anyone else' do
      expect(helper.can_set_diff_preview_in_email?(project, user)).to be_falsey
    end

    context 'when respecting the settings of a parent group' do
      context 'when a parent group has disabled diff previews' do
        it 'returns false for all users' do
          new_project = build_stubbed(:project, group: build_stubbed(:group))
          allow(new_project.group).to receive(:show_diff_preview_in_email?).and_return(false)

          expect(helper.can_set_diff_preview_in_email?(new_project, new_project.owner)).to be_falsey
          expect(helper.can_set_diff_preview_in_email?(new_project, user)).to be_falsey
        end
      end
    end
  end

  describe '#load_pipeline_status' do
    it 'loads the pipeline status in batch' do
      helper.load_pipeline_status([project])
      # Skip lazy loading of the `pipeline_status` attribute
      pipeline_status = project.instance_variable_get(:@pipeline_status)

      expect(pipeline_status).to be_a(Gitlab::Cache::Ci::ProjectPipelineStatus)
    end
  end

  describe '#load_catalog_resources' do
    let_it_be(:projects) { Project.all.to_a }

    it 'does not execute a database query when project.catalog_resource is accessed' do
      helper.load_catalog_resources(projects)

      queries = ActiveRecord::QueryRecorder.new do
        projects.each(&:catalog_resource)
      end

      expect(queries).not_to exceed_query_limit(0)
    end
  end

  describe '#last_pipeline_from_status_cache' do
    before do
      # clear cross-example caches
      project_with_repo.pipeline_status.delete_from_cache
      project_with_repo.instance_variable_set(:@pipeline_status, nil)
    end

    context 'without a pipeline' do
      it 'returns nil', :aggregate_failures do
        expect(::Gitlab::GitalyClient).to receive(:call).at_least(:once).and_call_original
        actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
        expect(actual_pipeline).to be_nil
      end

      context 'when pipeline_status is loaded' do
        before do
          project_with_repo.pipeline_status # this loads the status
        end

        it 'returns nil without calling gitaly when there is no pipeline', :aggregate_failures do
          expect(::Gitlab::GitalyClient).not_to receive(:call)
          actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
          expect(actual_pipeline).to be_nil
        end
      end

      context 'when FF load_last_pipeline_from_pipeline_status is disabled' do
        before do
          stub_feature_flags(last_pipeline_from_pipeline_status: false)
        end

        it 'returns nil', :aggregate_failures do
          expect(project_with_repo).not_to receive(:pipeline_status)
          actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
          expect(actual_pipeline).to be_nil
        end
      end
    end

    context 'with a pipeline' do
      let_it_be(:pipeline) { create(:ci_pipeline, project: project_with_repo) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Fetched by the pipeline status cache

      it 'returns the latest pipeline', :aggregate_failures do
        expect(::Gitlab::GitalyClient).to receive(:call).at_least(:once).and_call_original
        actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
        expect(actual_pipeline).to eq pipeline
      end

      context 'when pipeline_status is loaded' do
        before do
          project_with_repo.pipeline_status # this loads the status
        end

        it 'returns the latest pipeline without calling gitaly' do
          expect(::Gitlab::GitalyClient).not_to receive(:call)
          actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
          expect(actual_pipeline).to eq pipeline
        end

        context 'when FF load_last_pipeline_from_pipeline_status is disabled' do
          before do
            stub_feature_flags(last_pipeline_from_pipeline_status: false)
          end

          it 'returns the latest pipeline', :aggregate_failures do
            expect(project_with_repo).not_to receive(:pipeline_status)
            actual_pipeline = last_pipeline_from_status_cache(project_with_repo)
            expect(actual_pipeline).to eq pipeline
          end
        end
      end
    end
  end

  describe '#show_no_ssh_key_message?' do
    context 'when user has no keys' do
      it 'returns true' do
        expect(helper.show_no_ssh_key_message?(project)).to be_truthy
      end
    end

    context 'when user has an ssh key' do
      it 'returns false' do
        create(:personal_key, user: user) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried by the SSH key check

        expect(helper.show_no_ssh_key_message?(project)).to be_falsey
      end
    end
  end

  describe '#show_no_password_message?' do
    context 'when user has password set' do
      it 'returns false' do
        expect(helper.show_no_password_message?).to be_falsey
      end
    end

    context 'when user has hidden the message' do
      it 'returns false' do
        allow(helper).to receive(:cookies).and_return(hide_no_password_message: true)

        expect(helper.show_no_password_message?).to be_falsey
      end
    end

    context 'when user requires a password for Git' do
      it 'returns true' do
        allow(user).to receive(:require_password_creation_for_git?).and_return(true)

        expect(helper.show_no_password_message?).to be_truthy
      end
    end

    context 'when user requires a personal access token for Git' do
      it 'returns true' do
        allow(user).to receive_messages(
          require_password_creation_for_git?: false,
          require_personal_access_token_creation_for_git_auth?: true
        )

        expect(helper.show_no_password_message?).to be_truthy
      end
    end
  end

  describe '#no_password_message' do
    let(:user) { build_stubbed(:user, password_automatically_set: true) }

    context 'when password authentication is enabled for Git' do
      it 'returns message prompting user to set password or set up a PAT' do
        stub_application_setting(password_authentication_enabled_for_git?: true)

        expect(helper.no_password_message).to eq(
          'Your account is authenticated with SSO or SAML. ' \
            'To push and pull over HTTP with Git using this account, ' \
            'you must <a href="/-/user_settings/password/edit">set a password</a> or ' \
            '<a href="/-/user_settings/personal_access_tokens">set up a personal access token</a> ' \
            'to use instead of a password.'
        )
      end
    end

    context 'when password authentication is disabled for Git' do
      it 'returns message prompting user to set up a PAT' do
        stub_application_setting(password_authentication_enabled_for_git?: false)

        expect(helper.no_password_message).to eq(
          'Your account is authenticated with SSO or SAML. ' \
            'To push and pull over HTTP with Git using this account, ' \
            'you must <a href="/-/user_settings/personal_access_tokens">set up a personal access token</a> ' \
            'to use instead of a password.'
        )
      end
    end
  end

  describe '#link_to_project' do
    let(:group)   { build_stubbed(:group, name: 'group name with space') }
    let(:project) { build_stubbed(:project, group: group, name: 'project name with space') }

    subject(:project_link) { link_to_project(project) }

    it 'returns an HTML link to the project' do
      expect(project_link).to match(%r{/#{group.full_path}/#{project.path}})
      expect(project_link).to include('group name with space /')
      expect(project_link).to include('project name with space')
    end
  end

  describe '#link_to_member_avatar' do
    let(:user) { build_stubbed(:user) }
    let(:expected) { 'avatar.png' }

    before do
      allow(helper).to receive(:avatar_icon_for_user).with(user, 16).and_return(expected)
    end

    it 'returns image tag for member avatar' do
      expect(helper).to receive(:image_tag).with(expected, { width: 16, class: %w[avatar avatar-inline s16], alt: "" })

      helper.link_to_member_avatar(user)

      expect(helper).to have_received(:avatar_icon_for_user).with(user, 16)
    end

    it 'returns image tag with avatar class' do
      expect(helper).to receive(:image_tag).with(
        expected,
        { width: 16, class: %w[avatar avatar-inline s16 any-avatar-class], alt: "" }
      )

      helper.link_to_member_avatar(user, avatar_class: "any-avatar-class")

      expect(helper).to have_received(:avatar_icon_for_user).with(user, 16)
    end
  end

  describe '#link_to_member' do
    let(:group)   { build_stubbed(:group) }
    let(:project) { build_stubbed(:project, group: group) }
    let(:user)    { build_stubbed(:user, name: '<h1>Administrator</h1>') }

    describe 'using the default options' do
      it 'returns an HTML link to the user' do
        link = helper.link_to_member(user)

        expect(link).to match(%r{/#{user.username}})
      end

      it 'HTML escapes the name of the user' do
        link = helper.link_to_member(user)

        expect(link).to include(ERB::Util.html_escape(user.name))
        expect(link).not_to include(user.name)
      end
    end

    context 'when user is nil' do
      it 'returns "(deleted)"' do
        link = helper.link_to_member(nil)

        expect(link).to eq("(deleted)")
      end
    end
  end

  describe '#current_ref' do
    let(:repository) { project.repository }

    before do
      helper.instance_variable_set(:@repository, repository)
    end

    context 'when current_branch exists in the repository' do
      before do
        allow(helper).to receive(:current_branch).and_return(project.default_branch)
      end

      it 'returns the current branch' do
        expect(helper.send(:current_ref)).to eq(project.default_branch)
      end
    end

    context 'when @wiki is set' do
      before do
        allow(helper).to receive(:current_branch).and_return(nil)
        helper.instance_variable_set(:@wiki, instance_double(Wiki))
        helper.instance_variable_set(:@ref, 'abc123fakewikicommitsha')
      end

      it 'returns root_ref instead of the wiki commit SHA' do
        expect(helper.send(:current_ref)).to eq(repository.root_ref)
      end
    end

    context 'when @wiki is not set and current_branch does not exist' do
      before do
        allow(helper).to receive(:current_branch).and_return(nil)
      end

      context 'when @ref is set' do
        before do
          helper.instance_variable_set(:@ref, 'some-ref')
        end

        it 'returns @ref' do
          expect(helper.send(:current_ref)).to eq('some-ref')
        end
      end

      context 'when @ref is not set' do
        before do
          helper.instance_variable_set(:@ref, nil)
        end

        it 'falls back to root_ref' do
          expect(helper.send(:current_ref)).to eq(repository.root_ref)
        end
      end
    end
  end

  describe 'default_clone_protocol' do
    let(:user) { nil }

    context 'when user is not logged in and gitlab protocol is HTTP' do
      it 'returns HTTP' do
        expect(helper.send(:default_clone_protocol)).to eq('http')
      end
    end

    context 'when user is not logged in and gitlab protocol is HTTPS' do
      it 'returns HTTPS' do
        stub_config_setting(protocol: 'https')

        expect(helper.send(:default_clone_protocol)).to eq('https')
      end
    end
  end

  describe '#last_push_event' do
    let(:user) { instance_double(User) }
    let(:project) { instance_double(Project, id: 1) }

    context 'when there is no current_user' do
      let(:user) { nil }

      it 'returns nil' do
        expect(helper.last_push_event).to be_nil
      end
    end

    it 'returns recent push on the current project' do
      event = instance_double(Event)
      expect(user).to receive(:recent_push).with(project).and_return(event)

      expect(helper.last_push_event).to eq(event)
    end
  end

  describe '#push_to_create_project_command' do
    let(:user) { build_stubbed(:user, username: 'john') }

    it 'returns the command to push to create project over HTTP' do
      allow(Gitlab::CurrentSettings.current_application_settings).to receive(:enabled_git_access_protocol).and_return(
        'http'
      )

      expect(helper.push_to_create_project_command(user)).to eq(
        'git push --set-upstream http://test.host/john/$(git rev-parse --show-toplevel | xargs basename).git ' \
          '$(git rev-parse --abbrev-ref HEAD)'
      )
    end

    it 'returns the command to push to create project over SSH' do
      allow(Gitlab::CurrentSettings.current_application_settings).to receive(:enabled_git_access_protocol).and_return(
        'ssh'
      )

      expect(helper.push_to_create_project_command(user)).to eq(
        "git push --set-upstream #{Gitlab.config.gitlab.user}@localhost:" \
          'john/$(git rev-parse --show-toplevel | xargs basename).git $(git rev-parse --abbrev-ref HEAD)'
      )
    end
  end

  describe '#any_projects?' do
    it 'returns true when projects will be returned' do
      expect(helper.any_projects?(Project.all)).to be(true)
    end

    it 'returns false when no projects will be returned' do
      expect(helper.any_projects?(Project.none)).to be(false)
    end

    it 'returns true when using a non-empty Array' do
      expect(helper.any_projects?([project])).to be(true)
    end

    it 'returns false when using an empty Array' do
      expect(helper.any_projects?([])).to be(false)
    end

    it 'only executes a single query when a LIMIT is applied' do
      relation = Project.limit(1)
      recorder = ActiveRecord::QueryRecorder.new do
        2.times do
          helper.any_projects?(relation)
        end
      end

      expect(recorder.count).to eq(1)
    end
  end

  describe '#git_user_name' do
    let(:user) { build_stubbed(:user, name: 'John "A" Doe53') }

    it 'parses quotes in name' do
      expect(helper.send(:git_user_name)).to eq('John \"A\" Doe53')
    end
  end

  describe '#git_user_email' do
    context 'when not logged-in' do
      let(:user) { nil }

      it 'returns your@email.com' do
        expect(helper.send(:git_user_email)).to eq('your@email.com')
      end
    end

    context 'when user is logged in' do
      context 'when user has no configured commit email' do
        it 'returns the primary email' do
          expect(helper.send(:git_user_email)).to eq(user.email)
        end
      end

      context 'when user has a configured commit email' do
        before do
          confirmed_email = create(:email, :confirmed, user: user) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Required to save a confirmed commit email
          user.update!(commit_email: confirmed_email.email)
        end

        it 'returns the commit email' do
          expect(helper.send(:git_user_email)).to eq(user.commit_email)
        end
      end
    end
  end

  describe 'show_xcode_link' do
    let(:mac_ua) do
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_13_4) ' \
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/66.0.3359.139 Safari/537.36'
    end

    let(:ios_ua) do
      'Mozilla/5.0 (iPad; CPU OS 5_1_1 like Mac OS X) ' \
        'AppleWebKit/534.46 (KHTML, like Gecko) Version/5.1 Mobile/9B206 Safari/7534.48.3'
    end

    context 'when the repository is xcode compatible' do
      before do
        allow(project.repository).to receive(:xcode_project?).and_return(true)
      end

      it 'returns false if the visitor is not using macos' do
        allow(helper).to receive(:browser).and_return(Browser.new(ios_ua))

        expect(helper.show_xcode_link?(project)).to be(false)
      end

      it 'returns true if the visitor is using macos' do
        allow(helper).to receive(:browser).and_return(Browser.new(mac_ua))

        expect(helper.show_xcode_link?(project)).to be(true)
      end
    end

    context 'when the repository is not xcode compatible' do
      before do
        allow(project.repository).to receive(:xcode_project?).and_return(false)
      end

      it 'returns false if the visitor is not using macos' do
        allow(helper).to receive(:browser).and_return(Browser.new(ios_ua))

        expect(helper.show_xcode_link?(project)).to be(false)
      end

      it 'returns false if the visitor is using macos' do
        allow(helper).to receive(:browser).and_return(Browser.new(mac_ua))

        expect(helper.show_xcode_link?(project)).to be(false)
      end
    end
  end

  describe '#explore_projects_tab?' do
    subject(:explore_tab) { helper.explore_projects_tab? }

    it 'returns true when on the "All" tab under "Explore projects"' do
      allow(request).to receive(:path) { explore_projects_path }

      expect(explore_tab).to be_truthy
    end

    it 'returns false when on the "Your projects" tab' do
      allow(request).to receive(:path) { dashboard_projects_path }

      expect(explore_tab).to be_falsey
    end
  end

  describe '#show_count?' do
    context 'with enabled flag' do
      it 'returns true if compact mode is disabled' do
        expect(helper.show_count?).to be_truthy
      end

      it 'returns false if compact mode is enabled' do
        expect(helper.show_count?(compact_mode: true)).to be_falsey
      end
    end

    context 'with disabled flag' do
      it 'returns false if disabled flag is true' do
        expect(helper.show_count?(disabled: true)).to be_falsey
      end

      it 'returns true if disabled flag is false' do
        expect(helper).to be_show_count
      end
    end
  end

  describe '#project_license_name(project)', :request_store do
    let(:repository) { project.repository }

    subject(:displayed_license_name) { project_license_name(project) }

    def license_name
      project_license_name(project)
    end

    context 'when gitaly is working appropriately' do
      let(:license) { ::Gitlab::Git::DeclaredLicense.new(key: 'mit', name: 'MIT License') }

      before do
        allow(repository).to receive(:license).and_return(license)
      end

      it 'returns the license name' do
        expect(displayed_license_name).to eq(license.name)
        expect(repository).to have_received(:license).once
      end

      it 'memoizes the value' do
        expect do
          2.times { expect(license_name).to eq(license.name) }
        end.to change { Gitlab::GitalyClient.get_request_count }.by_at_most(1)
        expect(repository).to have_received(:license).once
      end
    end

    context 'when gitaly is unreachable' do
      shared_examples 'returns nil and tracks exception' do
        it 'returns nil' do
          expect(displayed_license_name).to be_nil
          expect(repository).to have_received(:license).once
        end

        it 'tracks the exception' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
            an_instance_of(exception)
          )

          subject
          expect(repository).to have_received(:license).once
        end

        it 'memoizes the nil value' do
          expect do
            2.times { expect(license_name).to be_nil }
          end.to change { Gitlab::GitalyClient.get_request_count }.by_at_most(1)
          expect(repository).to have_received(:license).once
        end
      end

      before do
        allow(repository).to receive(:license).and_raise(exception)
      end

      context "on Gitlab::Git::CommandError" do
        let(:exception) { Gitlab::Git::CommandError }

        it_behaves_like 'returns nil and tracks exception'
      end

      context "on GRPC::Unavailable" do
        let(:exception) { GRPC::Unavailable }

        it_behaves_like 'returns nil and tracks exception'
      end

      context "on GRPC::DeadlineExceeded" do
        let(:exception) { GRPC::DeadlineExceeded }

        it_behaves_like 'returns nil and tracks exception'
      end
    end
  end

  describe '#show_lfs_misconfiguration_banner?' do
    before do
      allow(project).to receive(:lfs_enabled?).and_return(true)
      allow(project.repository).to receive(:has_gitattributes?).and_return(true)
    end

    subject { helper.show_lfs_misconfiguration_banner?(project) }

    it { is_expected.to be_falsey }

    context 'when the project contains an lfs_object' do
      context 'when it belongs to the project repository' do
        before_all do
          create(:lfs_objects_project, :project_repository_type, project: project) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried by the LFS repository type scope
        end

        it { is_expected.to be_falsey }

        context 'when it does not have a .gitattributes file' do
          before do
            allow(project.repository).to receive(:has_gitattributes?).and_return(false)
          end

          it { is_expected.to be_truthy }

          context 'when lfs is not enabled' do
            before do
              allow(project).to receive(:lfs_enabled?).and_return(false)
            end

            it { is_expected.to be_falsey }
          end

          context 'when user has dismissed the callout' do
            before do
              allow(user).to receive(:dismissed_callout_for_project?)
                .with(feature_name: :lfs_misconfiguration_banner, project: project)
                .and_return(true)
            end

            it { is_expected.to be_falsey }
          end
        end
      end

      context 'when it belongs to the wiki repository' do
        before do
          allow(project.repository).to receive(:has_gitattributes?).and_return(false)
          create(:lfs_objects_project, :wiki_repository_type, project: project) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Must be excluded by the LFS query
        end

        it { is_expected.to be_falsey }
      end

      context 'when it belongs to the design repository' do
        before do
          allow(project.repository).to receive(:has_gitattributes?).and_return(false)
          create(:lfs_objects_project, :design_repository_type, project: project) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Must be excluded by the LFS query
        end

        it { is_expected.to be_falsey }
      end

      context 'when it does not have a repository_type' do
        before do
          allow(project.repository).to receive(:has_gitattributes?).and_return(false)
          create(:lfs_objects_project, :null_repository_type, project: project) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Must be excluded by the LFS query
        end

        it { is_expected.to be_falsey }
      end
    end
  end

  describe '#push_project_breadcrumbs' do
    subject(:breadcrumbs) { helper.push_project_breadcrumbs(project) }

    it 'enqueues the elements in the breadcrumb schema list in the correct order' do
      expect(helper).to receive(:push_to_schema_breadcrumb)
        .with(project.namespace.name, user_path(project.owner)).ordered
      expect(helper).to receive(:push_to_schema_breadcrumb).with(project.name, project_path(project), nil).ordered

      breadcrumbs
    end

    context 'for a personal project' do
      let(:json_breadcrumbs) { Gitlab::Json::SafeParser.parse(helper.breadcrumbs_as_json) }
      let(:schema_breadcrumbs) { Gitlab::Json::SafeParser.parse(helper.schema_breadcrumb_json)['itemListElement'] }

      before do
        owner = build_stubbed(:user, :with_namespace, name: owner_name)

        helper.push_project_breadcrumbs(build_stubbed(:project, namespace: owner.namespace))
      end

      context 'with special characters such as ampersands in the owner name' do
        let(:owner_name) { 'Tom & Jerry' }

        it 'does not HTML-escape them', :aggregate_failures do
          expect(json_breadcrumbs.first['text']).to eq('Tom & Jerry')
          expect(schema_breadcrumbs.first['name']).to eq('Tom & Jerry')
        end
      end

      context 'with malicious owner name' do
        let(:owner_name) { 'a<a class="fixed-top" href=/api/v4' }

        it 'escapes the malicious owner name in the serialized breadcrumbs #security', :aggregate_failures do
          expect(helper.breadcrumbs_as_json).not_to include('<')
          expect(helper.schema_breadcrumb_json).not_to include('<')
          expect(json_breadcrumbs.first['text']).to eq(owner_name)
          expect(schema_breadcrumbs.first['name']).to eq(owner_name)
        end
      end
    end

    it 'does not escape special characters such as ampersands in the project name' do
      project_with_special_chars = build_stubbed(:project)
      project_with_special_chars.name = 'R & D'

      allow(helper).to receive(:push_to_schema_breadcrumb)

      helper.push_project_breadcrumbs(project_with_special_chars)

      expect(helper).to have_received(:push_to_schema_breadcrumb)
        .with('R & D', project_path(project_with_special_chars), nil)
    end
  end

  describe '#transfer_project_message' do
    let(:project) { build_stubbed(:project, name: 'My Test  Project') }

    it 'includes the project full path' do
      result = helper.transfer_project_message(project)

      expect(result).to include('class="gl-whitespace-pre-wrap"')
      expect(result).to include(project.full_path)
    end
  end

  describe '#project_permissions_panel_data' do
    subject(:panel_data) { helper.project_permissions_panel_data(project) }

    before do
      allow(helper).to receive(:can?).and_return(true)
    end

    it 'includes project_permissions_settings' do
      settings = panel_data[:currentSettings]

      expect(settings).to include(
        packagesEnabled: !!project.packages_enabled,
        packageRegistryAllowAnyoneToPullOption: ::Gitlab::CurrentSettings.package_registry_allow_anyone_to_pull_option,
        visibilityLevel: project.visibility_level,
        requestAccessEnabled: !!project.request_access_enabled,
        issuesAccessLevel: project.project_feature.issues_access_level,
        repositoryAccessLevel: project.project_feature.repository_access_level,
        forkingAccessLevel: project.project_feature.forking_access_level,
        mergeRequestsAccessLevel: project.project_feature.merge_requests_access_level,
        buildsAccessLevel: project.project_feature.builds_access_level,
        wikiAccessLevel: project.project_feature.wiki_access_level,
        snippetsAccessLevel: project.project_feature.snippets_access_level,
        pagesAccessLevel: project.project_feature.pages_access_level,
        analyticsAccessLevel: project.project_feature.analytics_access_level,
        containerRegistryEnabled: !!project.container_registry_enabled,
        lfsEnabled: !!project.lfs_enabled,
        emailsEnabled: project.emails_enabled?,
        extendedPratExpiryWebhooksExecute: project.extended_prat_expiry_webhooks_execute?,
        showDefaultAwardEmojis: project.show_default_award_emojis?,
        securityAndComplianceAccessLevel: project.security_and_compliance_access_level,
        containerRegistryAccessLevel: project.project_feature.container_registry_access_level,
        environmentsAccessLevel: project.project_feature.environments_access_level,
        featureFlagsAccessLevel: project.project_feature.feature_flags_access_level,
        releasesAccessLevel: project.project_feature.releases_access_level,
        infrastructureAccessLevel: project.project_feature.infrastructure_access_level,
        modelExperimentsAccessLevel: project.project_feature.model_experiments_access_level,
        modelRegistryAccessLevel: project.project_feature.model_registry_access_level
      )
    end

    it 'includes membersPagePath' do
      expect(panel_data).to include(membersPagePath: project_project_members_path(project))
    end

    it 'includes emailsLockedByAncestor' do
      expect(panel_data).to include(emailsLockedByAncestor: nil)
    end

    it 'includes canAddCatalogResource' do
      allow(helper).to receive(:can?).and_return(false)

      expect(panel_data).to include(canAddCatalogResource: false)
    end

    it 'includes issuesHelpPath pointing to work items documentation' do
      expect(panel_data).to include(issuesHelpPath: '/help/user/work_items/_index.md')
    end
  end

  describe '#project_classes' do
    subject { helper.project_classes(project) }

    it { is_expected.to be_a(String) }

    context 'when PUC highlighting enabled' do
      before do
        project.warn_about_potentially_unwanted_characters = true
      end

      it { is_expected.to include('project-highlight-puc') }
    end

    context 'when PUC highlighting disabled' do
      before do
        project.warn_about_potentially_unwanted_characters = false
      end

      it { is_expected.not_to include('project-highlight-puc') }
    end
  end

  describe "#delete_confirm_phrase" do
    subject(:confirm_phrase) { helper.delete_confirm_phrase(project) }

    it 'includes the project path with namespace' do
      expect(confirm_phrase).to eq(project.path_with_namespace)
    end
  end

  context 'for fork security helpers' do
    using RSpec::Parameterized::TableSyntax

    describe "#able_to_see_merge_requests?" do
      subject(:can_see_merge_requests) { helper.able_to_see_merge_requests?(project, user) }

      where(:can_read_merge_request, :merge_requests_enabled, :expected) do
        false | false | false
        true | false | false
        false | true | false
        true | true | true
      end

      with_them do
        before do
          allow(project).to receive(:merge_requests_enabled?).and_return(merge_requests_enabled)
          allow(helper).to receive(:can?).with(user, :read_merge_request, project).and_return(can_read_merge_request)
        end

        it 'returns the correct response' do
          expect(can_see_merge_requests).to eq(expected)
        end
      end
    end

    describe "#able_to_see_issues?" do
      subject(:can_see_issues) { helper.able_to_see_issues?(project, user) }

      where(:can_read_issues, :issues_enabled, :expected) do
        false | false | false
        true | false | false
        false | true | false
        true | true | true
      end

      with_them do
        before do
          allow(project).to receive(:issues_enabled?).and_return(issues_enabled)
          allow(helper).to receive(:can?).with(user, :read_issue, project).and_return(can_read_issues)
        end

        it 'returns the correct response' do
          expect(can_see_issues).to eq(expected)
        end
      end
    end

    describe '#able_to_see_forks_count?' do
      subject(:can_see_forks_count) { helper.able_to_see_forks_count?(project, user) }

      where(:can_read_code, :forking_enabled, :expected) do
        false | false | false
        true  | false | false
        false | true  | false
        true  | true  | true
      end

      with_them do
        before do
          allow(project).to receive(:forking_enabled?).and_return(forking_enabled)
          allow(helper).to receive(:can?).with(user, :read_code, project).and_return(can_read_code)
        end

        it 'returns the correct response' do
          expect(can_see_forks_count).to eq(expected)
        end
      end
    end
  end

  describe '#project_forks_count' do
    let_it_be(:project) { create(:project, :public) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Forking needs a saved source project

    it 'returns the number of forks of the project' do
      fork_project(project)

      expect(helper.project_forks_count(project)).to eq(1)
    end
  end

  describe '#fork_button_data_attributes' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:project) { create(:project, :small_repo, :public) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- The helper checks for a nonempty repository

    project_forks_path = '/project/forks'
    project_new_fork_path = '/project/new/fork'
    user_fork_url = '/user/fork'

    common_data_attributes = {
      forks_count: 4,
      project_forks_url: project_forks_path,
      can_fork_project: "true",
      can_read_code: "true",
      new_fork_url: project_new_fork_path
    }

    data_attributes_with_user_fork_url = common_data_attributes.merge({ user_fork_url: user_fork_url })
    data_attributes_without_user_fork_url = common_data_attributes.merge({ user_fork_url: nil })

    subject { helper.fork_button_data_attributes(project) }

    where(:has_user, :project_already_forked, :has_groups_allowing_project_creation, :expected) do
      false | false | false | nil
      true  | false | false | data_attributes_without_user_fork_url
      true  | false | true  | data_attributes_without_user_fork_url
      true  | true  | false | data_attributes_with_user_fork_url
      true  | true  | true  | data_attributes_without_user_fork_url
    end

    with_them do
      before do
        current_user = user if has_user

        allow(helper).to receive(:current_user).and_return(current_user)
        allow(user.namespace).to receive(:find_fork_of).with(project)
          .and_return(project_already_forked ? build_stubbed(:project) : nil)
        allow(user).to receive(:has_groups_allowing_project_creation?).and_return(has_groups_allowing_project_creation)

        allow_next_instance_of(Projects::Forks::Counter) { |counter| allow(counter).to receive(:count).and_return(4) }

        user_fork_path = user_fork_url if project_already_forked
        allow(helper).to receive(:namespace_project_path).with(user, anything).and_return(user_fork_path)
        allow(helper).to receive(:new_project_fork_path).with(project).and_return(project_new_fork_path)
        allow(helper).to receive(:project_forks_path).with(project).and_return(project_forks_path)
      end

      it { is_expected.to eq(expected) }
    end

    context 'when the user has forked the project in their personal namespace' do
      let_it_be(:project) { create(:project, :small_repo, :public, namespace: user.namespace) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Forking needs a repository-backed source project
      let!(:forked_project) { fork_project(project, user, namespace: user.namespace) }

      it 'returns the path to the existing fork' do
        expect(helper.fork_button_data_attributes(project)).to include(
          user_fork_url: namespace_project_path(user, forked_project)
        )
      end
    end
  end

  describe '#star_count_data_attributes' do
    before do
      allow_next_instance_of(Projects::Stars, user) do |stars|
        allow(stars).to receive(:starred?).with(project).and_return(starred)
      end
      allow(helper).to receive(:new_session_path).and_return(sign_in_path)
      allow(project).to receive(:star_count).and_return(5)
    end

    let(:sign_in_path) { 'sign/in/path' }
    let(:common_data_attributes) do
      {
        project_id: project.id,
        sign_in_path: sign_in_path,
        star_count: 5,
        starrers_path: "/#{project.full_path}/-/starrers"
      }
    end

    subject { helper.star_count_data_attributes(project) }

    context 'when user has already starred the project' do
      let(:starred) { true }
      let(:expected) { common_data_attributes.merge({ starred: "true" }) }

      it { is_expected.to eq(expected) }
    end

    context 'when user has not starred the project' do
      let(:starred) { false }
      let(:expected) { common_data_attributes.merge({ starred: "false" }) }

      it { is_expected.to eq(expected) }
    end
  end

  describe '#notification_data_attributes' do
    before do
      allow(helper).to receive(:help_page_path).and_return(notification_help_path)
      allow(project).to receive(:emails_disabled?).and_return(false)
    end

    let(:notification_help_path) { 'notification/help/path' }
    let(:notification_dropdown_items) { '["global","watch","participating","mention","disabled"]' }

    context "when returning default user notification settings" do
      let(:expected) do
        {
          emails_disabled: "false",
          notification_dropdown_items: notification_dropdown_items,
          notification_help_page_path: notification_help_path,
          notification_level: "global"
        }
      end

      subject { helper.notification_data_attributes(project) }

      it { is_expected.to eq(expected) }
    end

    context "when returning configured users notification settings" do
      before do
        allow(project).to receive(:emails_disabled?).and_return(true)
        setting = user.notification_settings_for(project)
        setting.level = :watch
        setting.save!
      end

      let(:expected) do
        {
          emails_disabled: "true",
          notification_dropdown_items: notification_dropdown_items,
          notification_help_page_path: notification_help_path,
          notification_level: "watch"
        }
      end

      subject { helper.notification_data_attributes(project) }

      it { is_expected.to eq(expected) }
    end
  end

  describe '#home_panel_data_attributes' do
    using RSpec::Parameterized::TableSyntax

    where(:can_read_project, :is_empty_repo, :is_admin, :has_admin_path) do
      true  | true  | true  | true
      false | false | true  | true
      true  | true  | false | false
      false | false | false | false
    end

    with_them do
      before do
        allow(helper).to receive_messages(
          project_more_action_data: {},
          fork_button_data_attributes: nil,
          notification_data_attributes: nil,
          star_count_data_attributes: {}
        )
        allow(helper).to receive(:can?).with(user, :read_project, project).and_return(can_read_project)
        allow(project).to receive(:empty_repo?).and_return(is_empty_repo)
        allow(user).to receive(:can_admin_all_resources?).and_return(is_admin)
      end

      let(:expected) do
        {
          admin_path: (admin_project_path(project) if has_admin_path),
          can_read_project: can_read_project.to_s,
          is_project_empty: is_empty_repo.to_s,
          project_id: project.id,
          project_full_path: project.full_path
        }
      end

      subject { helper.home_panel_data_attributes }

      it { is_expected.to include(expected) }
    end

    describe 'dropdown attributes' do
      let_it_be_with_reload(:project) { create(:project, :public) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates the access request setting

      before do
        assign(:project, project)
        allow(helper).to receive(:current_user).and_return(user)
      end

      subject(:result) { helper.home_panel_data_attributes }

      it 'sets path attributes' do
        expect(result).to include({
          request_access_path: "/#{project.full_path}/-/project_members/request_access",
          withdraw_access_request_path: "/#{project.full_path}/-/project_members/leave",
          dashboard_path: '/dashboard/projects'
        })
      end

      context 'when user can request access' do
        specify { expect(result[:can_request_access]).to eq('true') }
      end

      context 'when user cannot request access' do
        before do
          project.update!(request_access_enabled: false)
        end

        specify { expect(result[:can_request_access]).to eq('false') }
      end

      context 'when user can withdraw access' do
        let_it_be(:access_request) { create(:project_member, :guest, :access_request, project: project, user: user) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried to check whether access can be withdrawn

        specify { expect(result[:can_withdraw_access_request]).to eq('true') }
      end

      context 'when user cannot withdraw access' do
        specify { expect(result[:can_withdraw_access_request]).to eq('false') }
      end
    end
  end

  shared_examples 'configure import method modal' do
    context 'as a user' do
      it 'returns a link to contact an administrator' do
        allow(user).to receive(:can_admin_all_resources?).and_return(false)

        expect(subject).to have_text(
          "To enable importing projects from #{import_method}, " \
            "ask your GitLab administrator to configure OAuth integration"
        )
      end
    end

    context 'as an administrator' do
      it 'returns a link to configure bitbucket' do
        allow(user).to receive(:can_admin_all_resources?).and_return(true)

        expect(subject).to have_text(
          "To enable importing projects from #{import_method}, " \
            "as administrator you need to configure OAuth integration"
        )
      end
    end
  end

  describe '#import_from_bitbucket_message' do
    let(:import_method) { 'Bitbucket' }

    subject { helper.import_from_bitbucket_message }

    it_behaves_like 'configure import method modal'
  end

  describe "#archiving_available?" do
    subject(:archiving_available?) { helper.archiving_available?(project) }

    context 'with nil project' do
      let_it_be(:project) { nil }

      it { is_expected.to be(false) }
    end

    context 'with unsaved project' do
      let_it_be(:project) { build(:project) }

      it { is_expected.to be(false) }
    end

    shared_context 'with current user :archive_project permission' do |can_manage|
      before do
        allow(helper)
          .to receive(:can?)
          .with(user, :archive_project, project)
          .and_return(can_manage)
      end
    end

    context 'with an active project' do
      context 'when current user cannot manage archiving' do
        include_context 'with current user :archive_project permission', false

        it { is_expected.to be(false) }
      end

      context 'when current user can manage archiving' do
        include_context 'with current user :archive_project permission', true

        it { is_expected.to be(true) }
      end
    end

    context 'with an archived project' do
      before do
        project.archived = true
        project.save!
      end

      context 'when current user cannot manage archiving' do
        include_context 'with current user :archive_project permission', false

        it { is_expected.to be(false) }
      end

      context 'when current user can manage archiving' do
        include_context 'with current user :archive_project permission', true

        it { is_expected.to be(true) }
      end
    end
  end

  describe '#empty_repository_first_files_description' do
    using RSpec::Parameterized::TableSyntax

    let(:group) { build_stubbed(:group) }
    let(:empty_project) { build_stubbed(:project, :empty_repo, namespace: group) }

    subject(:description) { helper.empty_repository_first_files_description(empty_project) }

    developer_text = 'Files appear here after someone with the Developer, Maintainer, or Owner role adds them.'
    maintainer_text = 'Files appear here after someone with the Maintainer or Owner role adds them.'

    where(:protection, :text) do
      :protection_none                    | developer_text
      :protection_partial                 | developer_text
      :protected_after_initial_push       | developer_text
      :protected_against_developer_pushes | maintainer_text
      :protected_fully                    | maintainer_text
    end

    with_them do
      before do
        allow(group).to receive(:default_branch_protection_settings)
          .and_return(Gitlab::Access::BranchProtection.public_send(protection))
      end

      it 'names the roles that can add the first files', :aggregate_failures do
        expect(description).to include(text)
        expect(description).to have_link('Who can add the first files?',
          href: help_page_path('user/project/repository/branches/default.md',
            anchor: 'protect-initial-default-branches'),
          class: 'gl-link-inline')
      end
    end

    context 'when the project is read-only' do
      where(:archived, :deletion_scheduled) do
        true  | false
        false | true
      end

      with_them do
        before do
          allow(empty_project).to receive_messages(
            self_or_ancestors_archived?: archived,
            deletion_in_progress_or_scheduled_in_hierarchy_chain?: deletion_scheduled
          )
        end

        it 'says files cannot be added, without the help link', :aggregate_failures do
          expect(description).to eq('Files cannot be added while this project is read-only.')
          expect(description).to have_no_link('Who can add the first files?')
        end
      end
    end
  end

  describe '#show_dormant_project_deletion_banner?' do
    shared_examples 'does not show the banner' do |pass_project: true|
      it { expect(helper.show_dormant_project_deletion_banner?(pass_project ? project : nil)).to be(false) }
    end

    context 'with no project' do
      it_behaves_like 'does not show the banner', pass_project: false
    end

    context 'with unsaved project' do
      let_it_be(:project) { build(:project) }

      it_behaves_like 'does not show the banner'
    end

    context 'with the setting disabled' do
      before do
        stub_application_setting(delete_inactive_projects: false)
      end

      it_behaves_like 'does not show the banner'
    end

    context 'with the setting enabled' do
      before do
        stub_application_setting(delete_inactive_projects: true)
        stub_application_setting(inactive_projects_min_size_mb: 0)
        stub_application_setting(inactive_projects_send_warning_email_after_months: 1)
      end

      context 'with an active project' do
        it_behaves_like 'does not show the banner'
      end

      context 'with a dormant project' do
        before do
          project.statistics.storage_size = 1.megabyte
          project.last_activity_at = 1.year.ago
          project.save!
        end

        it 'shows the banner' do
          expect(helper.show_dormant_project_deletion_banner?(project)).to be(true)
        end
      end
    end
  end

  describe '#dormant_project_deletion_date' do
    let(:tracker) { instance_double(::Gitlab::DormantProjectsDeletionWarningTracker) }

    before do
      stub_application_setting(inactive_projects_delete_after_months: 2)
      stub_application_setting(inactive_projects_send_warning_email_after_months: 1)

      allow(::Gitlab::DormantProjectsDeletionWarningTracker).to receive(:new).with(project.id).and_return(tracker)
      allow(tracker).to receive(:scheduled_deletion_date).and_return('2022-03-01')
    end

    it 'returns the deletion date' do
      expect(helper.dormant_project_deletion_date(project)).to eq('2022-03-01')
    end
  end

  describe '#can_admin_associated_clusters?' do
    let_it_be_with_reload(:project) { create(:project) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Persists the cluster and namespace associations
    let_it_be(:namespace) { project }

    subject { helper.send(:can_admin_associated_clusters?, project) }

    before do
      allow(helper)
        .to receive(:can?)
        .with(user, :admin_cluster, namespace)
        .and_return(user_can_admin_cluster)
    end

    context 'when project has a cluster' do
      before_all do
        create(:cluster, projects: [namespace]) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried through project clusters
      end

      context 'if user can admin cluster' do
        let_it_be(:user_can_admin_cluster) { true }

        it { is_expected.to be_truthy }
      end

      context 'if user can not admin cluster' do
        let_it_be(:user_can_admin_cluster) { false }

        it { is_expected.to be_falsey }
      end
    end

    context 'when project has a group cluster' do
      let_it_be(:namespace) { create(:group) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Saved as the project namespace and cluster group

      before_all do
        project.update!(namespace: namespace)
        create(:cluster, :group, groups: [namespace]) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried through group clusters
      end

      context 'if user can admin cluster' do
        let_it_be(:user_can_admin_cluster) { true }

        it { is_expected.to be_truthy }
      end

      context 'if user can not admin cluster' do
        let_it_be(:user_can_admin_cluster) { false }

        it { is_expected.to be_falsey }
      end
    end

    context 'when project doesn\'t have a cluster' do
      context 'if user can admin cluster' do
        let_it_be(:user_can_admin_cluster) { true }

        it { is_expected.to be_falsey }
      end

      context 'if user can not admin cluster' do
        let_it_be(:user_can_admin_cluster) { false }

        it { is_expected.to be_falsey }
      end
    end
  end

  describe '#show_clusters_alert?' do
    using RSpec::Parameterized::TableSyntax

    subject { helper.show_clusters_alert?(project) }

    where(:is_gitlab_com, :user_can_admin_cluster, :expected) do
      false | false | false
      false | true  | false
      true  | false | false
      true  | true  | true
    end

    with_them do
      before do
        allow(::Gitlab).to receive(:com?).and_return(is_gitlab_com)
        allow(helper).to receive(:can_admin_associated_clusters?).and_return(user_can_admin_cluster)
      end

      it { is_expected.to eq(expected) }
    end
  end

  describe '#clusters_deprecation_alert_message' do
    subject(:alert_message) { helper.clusters_deprecation_alert_message }

    before do
      allow(helper).to receive(:has_active_license?).and_return(has_active_license)
    end

    context 'if user has an active licence' do
      let_it_be(:has_active_license) { true }

      it 'displays the correct messagee' do
        expect(alert_message).to eq(
          s_(
            'ClusterIntegration|The certificate-based Kubernetes integration is deprecated and will be removed ' \
              'in the future. You should %{linkStart}migrate to the GitLab agent for Kubernetes%{linkEnd}. ' \
              'For more information, see the %{deprecationLinkStart}deprecation epic%{deprecationLinkEnd}, ' \
              'or contact GitLab support.'
          )
        )
      end
    end

    context 'if user doesn\'t have an active licence' do
      let_it_be(:has_active_license) { false }

      it 'displays the correct message' do
        expect(alert_message).to eq(
          s_(
            'ClusterIntegration|The certificate-based Kubernetes integration is deprecated and will be removed ' \
              'in the future. You should %{linkStart}migrate to the GitLab agent for Kubernetes%{linkEnd}. ' \
              'For more information, see the %{deprecationLinkStart}deprecation epic%{deprecationLinkEnd}.'
          )
        )
      end
    end
  end

  describe '#project_coverage_chart_data_attributes' do
    let(:ref) { 'ref' }
    let(:daily_coverage_options) do
      {
        base_params: {
          start_date: Date.current - 90.days,
          end_date: Date.current,
          ref_path: project.repository.expand_ref(ref),
          param_type: 'coverage'
        },
        download_path: namespace_project_ci_daily_build_group_report_results_path(
          namespace_id: project.namespace,
          project_id: project,
          format: :csv
        ),
        graph_api_path: namespace_project_ci_daily_build_group_report_results_path(
          namespace_id: project.namespace,
          project_id: project,
          format: :json
        )
      }
    end

    it 'returns project data to render coverage chart' do
      expect(helper.project_coverage_chart_data_attributes(daily_coverage_options, ref)).to include(
        graph_endpoint: start_with(daily_coverage_options.fetch(:graph_api_path)),
        graph_start_date: daily_coverage_options.dig(:base_params, :start_date).strftime('%b %d'),
        graph_end_date: daily_coverage_options.dig(:base_params, :end_date).strftime('%b %d'),
        graph_ref: ref,
        graph_csv_path: start_with(daily_coverage_options.fetch(:download_path))
      )
    end
  end

  describe '#localized_project_human_access' do
    using RSpec::Parameterized::TableSyntax

    where(:key, :localized_project_human_access) do
      Gitlab::Access::NO_ACCESS           | _('No access')
      Gitlab::Access::MINIMAL_ACCESS      | _("Minimal Access")
      Gitlab::Access::GUEST               | _('Guest')
      Gitlab::Access::PLANNER             | _('Planner')
      Gitlab::Access::REPORTER            | _('Reporter')
      Gitlab::Access::SECURITY_MANAGER    | _('Security Manager')
      Gitlab::Access::DEVELOPER           | _('Developer')
      Gitlab::Access::MAINTAINER          | _('Maintainer')
      Gitlab::Access::OWNER               | _('Owner')
    end

    with_them do
      it 'with correct key' do
        expect(helper.localized_project_human_access(key)).to eq(localized_project_human_access)
      end
    end
  end

  describe '#vue_fork_divergence_data' do
    it 'returns empty hash when fork source is not available' do
      expect(helper.vue_fork_divergence_data(project, 'ref')).to eq({})
    end

    context 'when fork source is available' do
      let_it_be(:fork_network) { create(:fork_network, root_project: project_with_repo) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Looked up when resolving fork lineage
      let_it_be(:source_project) { project_with_repo }

      before_all do
        project.fork_network = fork_network
        project.add_developer(user)
        source_project.add_developer(user)
      end

      it 'returns the data related to fork divergence' do
        ahead_path =
          "/#{project.full_path}/-/compare/#{source_project.default_branch}...ref?from_project_id=#{source_project.id}"
        behind_path =
          "/#{source_project.full_path}/-/compare/ref...#{source_project.default_branch}?from_project_id=#{project.id}"
        create_mr_path = "/#{project.full_path}/-/merge_requests/new?merge_request%5Bsource_branch%5D=ref" \
          "&merge_request%5Btarget_branch%5D=#{source_project.default_branch}" \
          "&merge_request%5Btarget_project_id%5D=#{source_project.id}"

        expect(helper.vue_fork_divergence_data(project, 'ref')).to eq({
          project_path: project.full_path,
          selected_branch: 'ref',
          source_name: source_project.full_name,
          source_path: project_path(source_project),
          can_sync_branch: 'false',
          ahead_compare_path: ahead_path,
          behind_compare_path: behind_path,
          source_default_branch: source_project.default_branch,
          create_mr_path: create_mr_path,
          view_mr_path: nil
        })
      end

      it 'returns view_mr_path if a merge request for the branch exists' do
        merge_request =
          create(:merge_request, source_project: project, target_project: project_with_repo, # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried by source branch
            source_branch: project.default_branch, target_branch: project_with_repo.default_branch)

        expect(helper.vue_fork_divergence_data(project, project.default_branch)).to include({
          can_sync_branch: 'true',
          create_mr_path: nil,
          view_mr_path: "/#{source_project.full_path}/-/merge_requests/#{merge_request.iid}"
        })
      end

      context 'when a user cannot create a merge request' do
        using RSpec::Parameterized::TableSyntax

        where(:project_role, :source_project_role) do
          :guest | :developer
          :developer | :guest
        end

        with_them do
          it 'create_mr_path is nil' do
            project.add_member(user, project_role)
            source_project.add_member(user, source_project_role)

            expect(helper.vue_fork_divergence_data(project, 'ref')).to include({
              create_mr_path: nil, view_mr_path: nil
            })
          end
        end
      end
    end
  end

  describe '#remote_mirror_setting_enabled?' do
    it 'returns false' do
      expect(helper.remote_mirror_setting_enabled?).to be_falsy
    end
  end

  describe '#show_built_in_project_templates_tab?' do
    it 'returns true' do
      expect(helper.show_built_in_project_templates_tab?).to be(true)
    end
  end

  describe '#http_clone_url_to_repo' do
    before do
      allow(project).to receive(:http_url_to_repo).and_return('http_url_to_repo')
    end

    subject(:http_url) { helper.http_clone_url_to_repo(project) }

    it { expect(http_url).to eq('http_url_to_repo') }
  end

  describe '#ssh_clone_url_to_repo' do
    before do
      allow(project).to receive(:ssh_url_to_repo).and_return('ssh_url_to_repo')
    end

    subject(:ssh_url) { helper.ssh_clone_url_to_repo(project) }

    it { expect(ssh_url).to eq('ssh_url_to_repo') }
  end

  describe '#can_view_branch_rules?' do
    subject { helper.can_view_branch_rules? }

    context 'when user is a maintainer' do
      before_all { project.add_maintainer(user) }

      it { is_expected.to be_truthy }
    end

    context 'when user is a developer' do
      before_all { project.add_developer(user) }

      it { is_expected.to be_falsey }
    end
  end

  describe '#can_push_code?' do
    subject { helper.can_push_code? }

    context 'when user is nil' do
      let(:user) { nil }

      it { is_expected.to be_falsey }
    end

    context 'when user is a developer on the project' do
      before_all { project.add_developer(user) }

      it { is_expected.to be_truthy }
    end

    context 'when user is a reporter on the project' do
      before_all { project.add_reporter(user) }

      it { is_expected.to be_falsey }
    end
  end

  describe '#can_admin_associated_clusters?(project)' do
    using RSpec::Parameterized::TableSyntax

    where(
      :project_clusters_exist,
      :user_can_admin_project_clusters,
      :group_clusters_exist,
      :user_can_admin_group_clusters,
      :expected
    ) do
      false | false | false | false | false
      true  | false | false | false | false
      false | true  | false | false | false
      false | false | true  | false | false
      false | false | false | true  | false
      true  | true  | false | false | true
      false | false | true  | true  | true
      true  | true  | true  | true  | true
    end

    with_them do
      subject { helper.can_admin_associated_clusters?(project) }

      let(:clusters) { [instance_double(Clusters::Cluster)] }
      let(:group) { instance_double(Group) }

      before do
        allow(helper)
          .to receive(:can?).with(user, :admin_cluster, project)
          .and_return(user_can_admin_project_clusters)

        allow(project).to receive_messages(clusters: project_clusters_exist ? clusters : [], group: group)
        allow(group)
          .to receive(:clusters)
          .and_return(group_clusters_exist ? clusters : [])
        allow(helper)
          .to receive(:can?).with(user, :admin_cluster, project.group)
          .and_return(user_can_admin_group_clusters)
      end

      it { is_expected.to eq(expected) }
    end
  end

  describe '#branch_rules_path' do
    subject { helper.branch_rules_path }

    it { is_expected.to eq(project_settings_repository_path(project, anchor: 'branch-rules')) }
  end

  describe '#visibility_level_content' do
    shared_examples 'returns visibility level content_tag' do
      let(:icon) { '<svg>fake visib level icon</svg>'.html_safe }
      let(:description) { 'Fake visib desc' }

      before do
        allow(helper).to receive_messages(visibility_icon_description: description, visibility_level_icon: icon)
      end

      it 'returns visibility level content_tag' do
        expected_result = "<button class=\"has-tooltip gl-border-0 gl-bg-transparent gl-p-0 gl-leading-0 " \
          "gl-text-inherit\" data-placement=\"top\" title=\"#{description}\" type=\"button\" " \
          "aria-label=\"#{description}\">#{icon}</button>"
        expect(helper.visibility_level_content(project)).to eq(expected_result)
      end

      it 'returns visibility level content_tag with extra CSS classes' do
        expected_result = "<button class=\"has-tooltip gl-border-0 gl-bg-transparent gl-p-0 gl-leading-0 " \
          "gl-text-inherit extra-class\" data-placement=\"top\" title=\"#{description}\" type=\"button\" " \
          "aria-label=\"#{description}\">#{icon}</button>"

        expect(helper).to receive(:visibility_level_icon)
          .with(anything, options: { class: 'extra-icon-class', variant: nil })
          .and_return(icon)
        result = helper.visibility_level_content(project, css_class: 'extra-class', icon_css_class: 'extra-icon-class')
        expect(result).to eq(expected_result)
      end
    end

    it_behaves_like 'returns visibility level content_tag'
  end

  describe '#show_invalid_gpg_key_message?' do
    subject { helper.show_invalid_gpg_key_message?(project) }

    it { is_expected.to be_falsey }

    context 'when beyond identity is disabled for a project' do
      let(:integration) { build_stubbed(:beyond_identity_integration, :instance, active: false) }

      before do
        allow(project).to receive(:beyond_identity_integration).and_return(integration)
      end

      it { is_expected.to be_falsey }
    end

    context 'when beyond identity is enabled for a project' do
      let(:integration) { build_stubbed(:beyond_identity_integration, :instance) }

      before do
        allow(project).to receive(:beyond_identity_integration).and_return(integration)
      end

      context 'with GPG keys' do
        let_it_be_with_reload(:gpg_key) { create(:gpg_key, externally_verified: false, user: user) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates and queries external verification

        before_all do
          create(:another_gpg_key, externally_verified: false, user: user) # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried by the GPG verification check
        end

        context 'when a GPG key failed external validation and one GPC key is externally validated' do
          before do
            gpg_key.update_column(:externally_verified, true)
          end

          it { is_expected.to be_falsey }
        end

        context 'when there are no GPG keys externally validated' do
          it { is_expected.to be_truthy }
        end
      end

      context 'when GPG keys are missing' do
        it { is_expected.to be_truthy }
      end
    end
  end

  describe '#dashboard_projects_app_data' do
    before do
      allow(user).to receive(:can_create_project?).and_return(true)
    end

    it 'returns expected json' do
      expect(Gitlab::Json::SafeParser.parse(helper.dashboard_projects_app_data)).to eq(
        {
          'initial_sort' => 'created_desc',
          'programming_languages' => ProgrammingLanguage.most_popular,
          'base_path' => '/',
          'can_create_project' => true
        }
      )
    end
  end

  describe '#show_dashboard_projects_welcome_page?' do
    where(:request_path, :authorized_projects, :result) do
      [
        [:root_path, [], true],
        [:root_dashboard_path, [], true],
        [:dashboard_projects_path, [], true],
        [:contributed_dashboard_projects_path, [], true],
        [:root_path, [ref(:project)], false],
        [:root_dashboard_path, [ref(:project)], false],
        [:dashboard_projects_path, [ref(:project)], false],
        [:contributed_dashboard_projects_path, [ref(:project)], false],
        [:starred_dashboard_projects_path, [], false],
        [:starred_dashboard_projects_path, [ref(:project)], false]
      ]
    end

    with_them do
      let(:request) { instance_double(ActionDispatch::Request, path: helper.send(request_path)) }
      let(:collection) { Project.where(id: authorized_projects) }

      before do
        allow(helper).to receive(:request).and_return(request)
        allow(user).to receive(:authorized_projects).and_return(collection)
      end

      it 'returns the correct boolean response' do
        expect(helper.show_dashboard_projects_welcome_page?).to eq(result)
      end
    end
  end

  describe '#project_pages_domain_choices' do
    subject(:domain_choices) { helper.project_pages_domain_choices }

    let(:pages_url) { "http://pages.example.com" }
    let(:blank_option) { [['Don’t enforce a primary domain', '']] }
    let(:gitlab_default_option) { [[pages_url, pages_url]] }

    before do
      allow(helper).to receive(:build_pages_url).with(project).and_return(pages_url)
    end

    context 'when the project has no pages domains' do
      it 'returns only the default options' do
        expect(domain_choices).to eq(options_for_select(blank_option + gitlab_default_option))
      end
    end

    context 'when the project has pages domains' do
      let!(:pages_domains) do
        [
          create(:pages_domain, project: project, domain: 'custom1.com'), # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried through the project pages domains
          create(:pages_domain, project: project, domain: 'custom2.com') # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Queried through the project pages domains
        ]
      end

      it 'returns default options and additional domain options' do
        domain_options = pages_domains.map { |domain| [domain.url, domain.url] }

        expect(domain_choices).to eq(options_for_select(blank_option + domain_options + gitlab_default_option))
      end
    end
  end

  describe '#project_archive_settings_app_data' do
    subject { helper.project_archive_settings_app_data(project) }

    it 'returns correct data' do
      is_expected.to match({
        resource_type: 'project',
        resource_id: project.id,
        resource_path: including(project.full_path),
        help_path: '/help/user/project/working_with_projects.md#archive-a-project',
        marked_for_deletion: 'false'
      })
    end

    context 'when project is marked for deletion' do
      before do
        project.update!(marked_for_deletion_at: Date.current)
      end

      it { is_expected.to match(hash_including(marked_for_deletion: 'true')) }
    end

    context 'when project deletion is in progress' do
      before do
        project.update!(pending_delete: true)
      end

      it { is_expected.to match(hash_including(marked_for_deletion: 'true')) }
    end
  end

  describe '#project_general_settings_data' do
    subject(:data) { helper.project_general_settings_data(project) }

    it 'returns the general settings data' do
      expect(data).to include(
        project_id: project.id,
        project_name: project.name,
        project_description: project.description,
        project_avatar_removable: 'false',
        max_description_length: Project::MAX_DESCRIPTION_LENGTH,
        form_action: project_path(project),
        organization_id: project.organization.id,
        external_authorization_enabled: 'false'
      )
    end

    context 'when the project has an uploaded avatar' do
      before do
        project.update!(avatar: fixture_file_upload('spec/fixtures/dk.png'))
      end

      it 'marks the avatar as removable' do
        expect(data).to include(project_avatar_removable: 'true')
      end
    end

    context 'when the user is an admin', :enable_admin_mode do
      let(:user) { build_stubbed(:admin) }

      it 'includes the service ping settings path' do
        expect(data[:service_ping_settings_path]).to be_present
      end
    end

    context 'when registration features can be prompted' do
      before do
        allow(helper).to receive(:registration_features_can_be_prompted?).and_return(true)
      end

      it 'shows the repository size limit CTA' do
        expect(data).to include(show_repository_size_limit_cta: 'true')
      end
    end

    context 'when registration features cannot be prompted' do
      before do
        allow(helper).to receive(:registration_features_can_be_prompted?).and_return(false)
      end

      it 'does not show the repository size limit CTA' do
        expect(data).to include(show_repository_size_limit_cta: 'false')
      end
    end
  end

  context 'with a project in a group' do
    let_it_be_with_reload(:ancestor) { create(:group) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates archived namespace settings
    let_it_be_with_reload(:project) { create(:project, group: ancestor) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- Updates the project archive state

    describe '#project_unarchive_settings_app_data' do
      subject { helper.project_unarchive_settings_app_data(project) }

      context 'when ancestor is not archived' do
        it 'returns correct data' do
          is_expected.to match({
            resource_type: 'project',
            resource_id: project.id,
            resource_path: including(project.full_path),
            ancestors_archived: 'false',
            help_path: '/help/user/project/working_with_projects.md#unarchive-a-project'
          })
        end
      end

      context 'when ancestor is archived' do
        before do
          ancestor.namespace_settings.update!(archived: true)
        end

        it 'returns correct data' do
          is_expected.to match({
            resource_type: 'project',
            resource_id: project.id,
            resource_path: including(project.full_path),
            ancestors_archived: 'true',
            help_path: '/help/user/project/working_with_projects.md#unarchive-a-project'
          })
        end
      end
    end

    describe '#show_archived_badge?' do
      subject { helper.show_archived_badge?(project) }

      context 'when project is archived' do
        before do
          project.update!(archived: true)
        end

        it { is_expected.to be(true) }
      end

      context 'when ancestor is archived' do
        before do
          ancestor.namespace_settings.update!(archived: true)
        end

        it { is_expected.to be(true) }
      end

      context 'when project and ancestor is not archived' do
        it { is_expected.to be(false) }
      end
    end
  end

  describe '#show_no_code_access_info?' do
    using RSpec::Parameterized::TableSyntax

    subject { helper.show_no_code_access_info?(project) }

    where(:signed_in, :repository_access_level, :empty_repo, :read_code, :expected) do
      true  | ProjectFeature::PRIVATE  | false | false | true
      true  | ProjectFeature::ENABLED  | false | false | true
      true  | ProjectFeature::PRIVATE  | false | true  | false
      true  | ProjectFeature::DISABLED | false | false | false
      true  | ProjectFeature::PRIVATE  | true  | false | false
      false | ProjectFeature::PRIVATE  | false | false | false
    end

    with_them do
      before do
        allow(helper).to receive(:current_user).and_return(signed_in ? user : nil)
        allow(project).to receive_messages(repository_access_level: repository_access_level, empty_repo?: empty_repo)
        allow(helper).to receive(:can?).with(user, :read_code, project).and_return(read_code)
      end

      it { is_expected.to be(expected) }
    end
  end

  describe '#show_no_wiki_access_info?' do
    using RSpec::Parameterized::TableSyntax

    subject { helper.show_no_wiki_access_info?(project) }

    where(:signed_in, :wiki_access_level, :read_wiki, :wiki_exists, :expected) do
      true  | ProjectFeature::PRIVATE  | false | true  | true
      true  | ProjectFeature::ENABLED  | false | true  | true
      true  | ProjectFeature::PRIVATE  | false | false | false
      true  | ProjectFeature::PRIVATE  | true  | true  | false
      true  | ProjectFeature::DISABLED | false | true  | false
      false | ProjectFeature::PRIVATE  | false | true  | false
    end

    with_them do
      before do
        allow(helper).to receive(:current_user).and_return(signed_in ? user : nil)
        allow(project).to receive_messages(wiki_access_level: wiki_access_level, wiki_repository_exists?: wiki_exists)
        allow(helper).to receive(:can?).with(user, :read_wiki, project).and_return(read_wiki)
      end

      it { is_expected.to be(expected) }
    end
  end

  describe '#can_show_last_commit_in_list?' do
    using RSpec::Parameterized::TableSyntax

    subject { helper.send(:can_show_last_commit_in_list?, project) }

    where(:read_cross_project, :read_commit_status, :expected) do
      true  | true  | true
      false | true  | false
      true  | false | false
      false | false | false
    end

    with_them do
      before do
        allow(helper).to receive(:can?).with(user, :read_cross_project).and_return(read_cross_project)
        allow(helper).to receive(:can?).with(user, :read_commit_status, project).and_return(read_commit_status)
      end

      it { is_expected.to eq(expected) }
    end
  end
end
