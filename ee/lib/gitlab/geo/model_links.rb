# frozen_string_literal: true

module Gitlab
  module Geo
    # Builds the links for a model record: the page of the resource that owns it, the documentation of its
    # feature and the Geo troubleshooting documentation. Links that don't apply to the record are left out.
    # Without a model record, only the troubleshooting link is returned.
    class ModelLinks
      VIEW_MODEL = 'view_model'
      MODEL_DOCS = 'model_docs'
      TROUBLESHOOTING = 'troubleshooting'
      # The GeoRegistryLinkType GraphQL enum is built from these.
      TYPES = [VIEW_MODEL, MODEL_DOCS, TROUBLESHOOTING].freeze

      def initialize(model, current_user:, only_path: false)
        @model = model
        @current_user = current_user
        @only_path = only_path
      end

      def links
        return [troubleshooting_link].compact if model.nil?

        [view_model_link, model_docs_link, troubleshooting_link].compact
      end

      private

      attr_reader :model, :current_user, :only_path

      delegate :help_page_url, to: :url_helpers, private: true

      # @note owner_page_for_model returns [text, link], or nil when the record has no owner page. Errors are
      #   reported and the link is left out, so building the links never raises.
      def view_model_link
        text, link = owner_page_for_model
        build_link(VIEW_MODEL, text, link) if link
      rescue StandardError, NotImplementedError => e
        Gitlab::ErrorTracking.track_exception(e, model_class: model.class.name, model_id: model.id)
        nil
      end

      # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity -- one branch per model reads best as one case
      def owner_page_for_model
        case model
        when ::Project then admin_project_page(model)
        when ::DesignManagement::Repository then admin_project_page(model.project)
        when ::SnippetRepository then owner_page(s_('Geo|View snippet'), model.snippet)
        when ::Projects::WikiRepository
          owner_page(s_('Geo|View wiki'), model.project && ::Wiki.for_container(model.project))
        when ::GroupWikiRepository
          owner_page(s_('Geo|View wiki'), model.group && ::Wiki.for_container(model.group))
        when ::MergeRequestDiff
          owner_page(s_('Geo|View merge request'), model.merge_request) do |merge_request|
            # The merge request page lists only regular, non-empty diffs as versions
            diff_id = model.id if model.regular? && !model.empty?
            url_helpers.diffs_project_merge_request_url(merge_request.project, merge_request, diff_id: diff_id)
          end
        when ::Ci::JobArtifact then owner_page(s_('Geo|View job'), model.job)
        when ::SupplyChain::Attestation
          model.build ? owner_page(s_('Geo|View job'), model.build) : admin_project_page(model.project)
        when ::Ci::PipelineArtifact then owner_page(s_('Geo|View pipeline'), model.pipeline)
        when ::Ci::SecureFile
          owner_page(s_('Geo|View CI/CD settings'), model.project) do |project|
            url_helpers.project_settings_ci_cd_url(project)
          end
        when ::PagesDeployment
          owner_page(s_('Geo|View Pages settings'), model.project) do |project|
            url_helpers.project_pages_url(project)
          end
        when ::Terraform::StateVersion
          owner_page(s_('Geo|View Terraform states'), model.project) do |project|
            url_helpers.project_terraform_index_url(project)
          end
        when ::Packages::PackageFile, ::Packages::Nuget::Symbol
          owner_page(s_('Geo|View package'), model.package)
        when ::Packages::Helm::MetadataCache, ::Packages::Debian::ProjectComponentFile
          owner_page(s_('Geo|View package registry'), model.project) do |project|
            url_helpers.project_packages_url(project)
          end
        when ::ContainerRepository
          owner_page(s_('Geo|View container repository'), model.project) do |project|
            url_helpers.project_container_registry_url(project, model)
          end
        when ::DependencyProxy::Blob, ::DependencyProxy::Manifest
          owner_page(s_('Geo|View dependency proxy'), model.group) do |group|
            url_helpers.group_dependency_proxy_url(group)
          end
        when ::Upload then upload_owner_page(model.model)
        end
      end
      # rubocop:enable Metrics/AbcSize, Metrics/CyclomaticComplexity

      def upload_owner_page(owner)
        case owner
        when ::Project then admin_project_page(owner)
        when ::Group then admin_group_page(owner)
        when ::Achievements::Achievement then admin_group_page(owner.namespace)
        when ::User then [s_('Geo|View user'), url_helpers.admin_user_url(owner)]
        when ::AbuseReport then [s_('Geo|View abuse report'), url_helpers.admin_abuse_report_url(owner)]
        when ::Projects::Topic then [s_('Geo|View topic'), url_helpers.edit_admin_topic_url(owner)]
        when ::Appearance then [s_('Geo|View appearance'), url_helpers.admin_application_settings_appearances_url]
        when ::Snippet then owner_page(s_('Geo|View snippet'), owner)
        when ::IssuableMetricImage then owner_page(s_('Geo|View issue'), owner.issue)
        when ::Organizations::OrganizationDetail then organization_page(owner.organization)
        when ::DesignManagement::Action
          owner_page(s_('Geo|View design'), owner.design) do |design|
            url_helpers.designs_project_issue_url(
              design.project, design.issue, vueroute: design.filename, version: owner.version_id
            )
          end
        when ::AlertManagement::MetricImage
          owner_page(s_('Geo|View alert'), owner.alert) do |alert|
            url_helpers.details_project_alert_management_url(alert.project, alert.iid)
          end
        end
      end

      def admin_project_page(project)
        [s_('Geo|View project'), url_helpers.admin_project_url(project)] if project
      end

      def admin_group_page(group)
        [s_('Geo|View group'), url_helpers.admin_group_url(group)] if group
      end

      def organization_page(organization)
        return unless ::Organizations::Release.enabled?(:org_pages, current_user)

        owner_page(s_('Geo|View organization'), organization)
      end

      def owner_page(text, owner)
        return unless owner

        [text, block_given? ? yield(owner) : Gitlab::UrlBuilder.build(owner)]
      end

      # @note docs_page_for_model returns [text, link], or nil when the record's feature has no documentation page.
      def model_docs_link
        text, link = docs_page_for_model
        build_link(MODEL_DOCS, text, link) if link
      end

      # rubocop:disable Metrics/CyclomaticComplexity -- one branch per model reads best as one case
      def docs_page_for_model
        case model
        when ::Project then [s_('Geo|Projects documentation'), help_page_url('user/project/_index.md')]
        when ::SnippetRepository then [s_('Geo|Snippets documentation'), help_page_url('user/snippets.md')]
        when ::Projects::WikiRepository
          [s_('Geo|Project wikis documentation'), help_page_url('user/project/wiki/_index.md')]
        when ::GroupWikiRepository
          [s_('Geo|Group wikis documentation'), help_page_url('user/project/wiki/group.md')]
        when ::DesignManagement::Repository
          [s_('Geo|Design management documentation'), help_page_url('user/project/issues/design_management.md')]
        when ::MergeRequestDiff
          [s_('Geo|Merge request diffs documentation'), help_page_url('user/project/merge_requests/versions.md')]
        when ::LfsObject then [s_('Geo|Git LFS documentation'), help_page_url('topics/git/lfs/_index.md')]
        when ::Ci::JobArtifact then [s_('Geo|Job artifacts documentation'), help_page_url('ci/jobs/job_artifacts.md')]
        when ::SupplyChain::Attestation
          [s_('Geo|SLSA documentation'), help_page_url('ci/pipeline_security/slsa/_index.md')]
        when ::Ci::SecureFile then [s_('Geo|Secure files documentation'), help_page_url('ci/secure_files/_index.md')]
        when ::PagesDeployment then [s_('Geo|Pages documentation'), help_page_url('user/project/pages/_index.md')]
        when ::Terraform::StateVersion
          [s_('Geo|Terraform state documentation'), help_page_url('user/infrastructure/iac/terraform_state.md')]
        when ::Packages::PackageFile
          [s_('Geo|Package registry documentation'), help_page_url('user/packages/package_registry/_index.md')]
        when ::Packages::Nuget::Symbol
          [s_('Geo|NuGet packages documentation'),
            help_page_url('user/packages/nuget_repository/_index.md', anchor: 'symbol-packages')]
        when ::Packages::Helm::MetadataCache
          [s_('Geo|Helm charts documentation'), help_page_url('user/packages/helm_repository/_index.md')]
        when ::Packages::Debian::ProjectComponentFile
          [s_('Geo|Debian packages documentation'), help_page_url('user/packages/debian_repository/_index.md')]
        when ::ContainerRepository
          [s_('Geo|Container registry documentation'), help_page_url('user/packages/container_registry/_index.md')]
        when ::DependencyProxy::Blob, ::DependencyProxy::Manifest
          [s_('Geo|Dependency proxy documentation'), help_page_url('user/packages/dependency_proxy/_index.md')]
        when ::Ai::DuoWorkflows::SessionFile
          [s_('Geo|GitLab Duo Chat attachments documentation'),
            help_page_url('user/gitlab_duo_chat/agentic_chat.md', anchor: 'attach-images')]
        when ::Upload then [s_('Geo|Uploads documentation'), help_page_url('administration/uploads.md')]
        end
      end
      # rubocop:enable Metrics/CyclomaticComplexity

      def troubleshooting_link
        return unless ::Gitlab::Geo.enabled?

        build_link(TROUBLESHOOTING, s_('Geo|View troubleshooting docs'),
          help_page_url('administration/geo/replication/troubleshooting/common.md'))
      end

      def build_link(type, text, link)
        { type: type, text: text, link: only_path ? path_for(link) : link }
      end

      # @note The base URL excludes the relative URL root, so stripping it keeps the root in the path.
      def path_for(link)
        base_url = Gitlab.config.gitlab.base_url
        return link unless link.start_with?("#{base_url}/")

        link.delete_prefix(base_url)
      end

      def url_helpers
        Gitlab::Routing.url_helpers
      end
    end
  end
end
