# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Zoekt::CodeQueryBuilder, feature_category: :global_search do
  subject(:result) { described_class.build(query: query, options: options) }

  let(:query) { 'test' }
  let(:current_user) { create(:user) }
  let(:auth) { instance_double(::Search::AuthorizationContext) }
  let(:fixtures_path) { 'ee/spec/fixtures/search/zoekt/' }
  let(:expected_extracted_result) do
    json_result = File.read(Rails.root.join(fixtures_path, extracted_result_path))
    ::Gitlab::Json.safe_parse(json_result).deep_symbolize_keys
  end

  before do
    allow(Search::AuthorizationContext).to receive(:new).and_return(auth)

    allow(auth).to receive(:get_access_levels_for_feature).with('repository')
        .and_return({ project: ::Gitlab::Access::GUEST, private_project: ::Gitlab::Access::PLANNER })

    stub_zoekt_features(traversal_id_search: true)
  end

  describe '#build' do
    context 'when project search' do
      let(:extracted_result_path) { 'search_project.json' }

      let(:options) do
        {
          features: 'repository',
          group_ids: [],
          project_id: 1,
          search_level: :project,
          use_traversal_id_queries: true
        }
      end

      it 'builds the correct object' do
        expect(result).to eq(expected_extracted_result)
      end
    end

    context 'when group search' do
      let(:extracted_result_path) { 'search_group_meta_project_id.json' }
      let_it_be(:group) { create(:group) }
      let(:large_project_id_1) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 1 }
      let(:large_project_id_2) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 2 }
      let(:large_project_id_3) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 3 }

      let(:options) do
        {
          features: 'repository',
          current_user: current_user,
          group_id: group.id,
          search_level: :group,
          use_traversal_id_queries: true
        }
      end

      before do
        guest_projects = class_double(
          ApplicationRecord,
          exists?: true,
          pluck_primary_key: [large_project_id_1, large_project_id_2, large_project_id_3]
        )
        allow(auth).to receive(:get_projects_for_user)
          .with(hash_including(search_level: :group, group_ids: [group.id]))
          .and_return(guest_projects)

        allow(auth).to receive(:get_traversal_ids_for_group)
          .with(group.id)
          .and_return("9970-")

        no_groups = class_double(ApplicationRecord, exists?: false)
        allow(auth).to receive(:get_groups_for_user)
          .with(a_hash_including(min_access_level: ::Gitlab::Access::GUEST,
            group_ids: [group.id],
            project_ids: [],
            search_level: :group))
          .and_return(no_groups)

        planner_groups = class_double(ApplicationRecord, exists?: true)
        allow(auth).to receive(:get_groups_for_user)
          .with(a_hash_including(min_access_level: ::Gitlab::Access::PLANNER,
            group_ids: [group.id],
            project_ids: [],
            search_level: :group))
          .and_return(planner_groups)

        allow(auth).to receive(:get_formatted_traversal_ids_for_groups)
          .with(planner_groups,
            group_ids: [group.id],
            project_ids: [],
            search_level: :group)
          .and_return(%w[9970-457- 9970-123-])

        no_projects = class_double(ApplicationRecord, exists?: false)
        allow(auth).to receive(:get_projects_with_custom_roles)
          .with(guest_projects)
          .and_return(no_projects)

        allow(auth).to receive(:get_groups_with_custom_roles)
          .with(no_groups)
          .and_return(no_groups)
      end

      it 'builds the correct object' do
        expect(result).to eq(expected_extracted_result)
      end

      context 'when traversal id search is disabled' do
        let(:extracted_result_path) { 'search_group_repo_ids.json' }
        let(:options) do
          {
            features: 'repository',
            current_user: current_user,
            group_id: group.id,
            use_traversal_id_queries: false,
            repo_ids: repo_ids
            # No search level needed when using repo ids
          }
        end

        context 'and repo ids are not provided' do
          let(:repo_ids) { nil }

          it 'raises an ArgumentError' do
            expect { result }.to raise_error(ArgumentError, 'Repo ids cannot be empty')
          end
        end

        context 'and repo ids are provided' do
          let(:repo_ids) { [1, 2, 3, 4, 5, 6] }

          it 'builds the correct object' do
            expect(result).to eq(expected_extracted_result)
          end
        end
      end
    end

    context 'when global search' do
      let(:extracted_result_path) { 'search_global_meta_project_id.json' }
      let(:large_project_id_1) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 1 }
      let(:large_project_id_2) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 2 }
      let(:large_project_id_3) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 3 }

      let(:options) do
        {
          features: 'repository',
          current_user: current_user,
          search_level: :global,
          use_traversal_id_queries: true
        }
      end

      before do
        guest_projects = class_double(ApplicationRecord, exists?: true, pluck_primary_key: [large_project_id_1])
        allow(auth).to receive(:get_projects_for_user)
          .with(
            hash_including(
              min_access_level: ::Gitlab::Access::GUEST,
              group_ids: [],
              project_ids: [],
              search_level: :global
            )
          ).and_return(guest_projects)

        planner_projects = class_double(
          ApplicationRecord,
          exists?: true,
          pluck_primary_key: [large_project_id_2, large_project_id_3]
        )
        allow(auth).to receive(:get_projects_for_user)
          .with(hash_including(min_access_level: ::Gitlab::Access::PLANNER, group_ids: [],
            project_ids: [], search_level: :global))
          .and_return(planner_projects)

        guest_groups = class_double(ApplicationRecord, exists?: true)
        allow(auth).to receive(:get_groups_for_user)
          .with(a_hash_including(min_access_level: ::Gitlab::Access::GUEST,
            group_ids: [],
            project_ids: [],
            search_level: :global))
          .and_return(guest_groups)

        planner_groups = class_double(ApplicationRecord, exists?: true)
        allow(auth).to receive(:get_groups_for_user)
          .with(a_hash_including(min_access_level: ::Gitlab::Access::PLANNER,
            group_ids: [],
            project_ids: [],
            search_level: :global))
          .and_return(planner_groups)

        allow(auth).to receive(:get_formatted_traversal_ids_for_groups)
          .with(guest_groups,
            group_ids: [],
            project_ids: [],
            search_level: :global)
          .and_return(%w[2270-])

        allow(auth).to receive(:get_formatted_traversal_ids_for_groups)
          .with(planner_groups,
            group_ids: [],
            project_ids: [],
            search_level: :global)
          .and_return(%w[9970-457- 9970-123-])

        no_projects = class_double(ApplicationRecord, exists?: false)
        allow(auth).to receive(:get_projects_with_custom_roles)
          .with(guest_projects)
          .and_return(no_projects)

        no_groups = class_double(ApplicationRecord, exists?: false)
        allow(auth).to receive(:get_groups_with_custom_roles)
          .with(guest_groups)
          .and_return(no_groups)
      end

      it 'builds the correct object' do
        expect(result).to eq(expected_extracted_result)
      end
    end

    context 'when search_level is not recognized' do
      let(:options) do
        {
          features: 'repository',
          group_ids: [],
          project_id: 1,
          search_level: :unrecognized,
          use_traversal_id_queries: true
        }
      end

      it 'raises the exception' do
        expect { result }.to raise_error(
          ArgumentError, "Unsupported search level for zoekt search: #{options[:search_level]}"
        )
      end
    end

    context 'when project IDs exceed uint32' do
      let(:large_project_id) { ::Search::Zoekt::Filters::MAX_32BIT_INTEGER + 1 }
      let(:extracted_result_path) { 'search_project_meta_project_id.json' }

      let(:options) do
        {
          features: 'repository',
          group_ids: [],
          project_id: large_project_id,
          search_level: :project,
          use_traversal_id_queries: true
        }
      end

      it 'uses meta project_id filter' do
        project_filter = result[:and][:children].find do |child|
          child.dig(:_context, :name) == 'project_id_search'
        end

        expect(project_filter).to have_key(:meta)
        expect(project_filter[:meta][:key]).to eq('project_id')
      end
    end

    context 'when project ID is within uint32 range' do
      let(:extracted_result_path) { 'search_project.json' }
      let(:options) do
        {
          features: 'repository',
          group_ids: [],
          project_id: 1,
          search_level: :project,
          use_traversal_id_queries: true
        }
      end

      it 'uses repo_ids filter' do
        project_filter = result[:and][:children].find do |child|
          child.dig(:_context, :name) == 'project_id_search'
        end

        expect(project_filter).to have_key(:repo_ids)
        expect(project_filter[:repo_ids]).to eq([1])
      end
    end

    describe 'filter ordering' do
      # Placing meta filters (like archived) between query_string and scoping filters
      # (repo_ids/traversal_ids) causes significant performance regression.
      # See https://gitlab.com/gitlab-org/gitlab/-/issues/586416
      def filter_names(result)
        result.dig(:and, :children).map do |child|
          child.dig(:_context, :name) || child.each_key.first.to_s
        end
      end

      context 'for project search' do
        let(:options) do
          {
            features: 'repository',
            group_ids: [],
            project_id: 1,
            search_level: :project,
            filters: { exclude_forks: false },
            use_traversal_id_queries: true
          }
        end

        before do
          stub_feature_flags(zoekt_search_meta_project_ids: false)
        end

        it 'places scoping filter before archived filter' do
          expect(filter_names(result)).to eq(%w[query_string project_id_search meta access_branches])
        end
      end

      context 'for group search' do
        let_it_be(:group) { create(:group) }

        let(:options) do
          {
            features: 'repository',
            current_user: current_user,
            group_id: group.id,
            search_level: :group,
            filters: { exclude_forks: false },
            use_traversal_id_queries: true
          }
        end

        before do
          stub_feature_flags(zoekt_search_meta_project_ids: false)

          guest_projects = class_double(ApplicationRecord, exists?: true, pluck_primary_key: [1, 56, 99])
          allow(auth).to receive(:get_projects_for_user)
            .with(hash_including(search_level: :group, group_ids: [group.id]))
            .and_return(guest_projects)

          allow(auth).to receive(:get_traversal_ids_for_group)
            .with(group.id)
            .and_return("9970-")

          no_groups = class_double(ApplicationRecord, exists?: false)
          allow(auth).to receive(:get_groups_for_user)
            .with(a_hash_including(min_access_level: ::Gitlab::Access::GUEST,
              group_ids: [group.id],
              project_ids: [],
              search_level: :group))
            .and_return(no_groups)

          planner_groups = class_double(ApplicationRecord, exists?: true)
          allow(auth).to receive(:get_groups_for_user)
            .with(a_hash_including(min_access_level: ::Gitlab::Access::PLANNER,
              group_ids: [group.id],
              project_ids: [],
              search_level: :group))
            .and_return(planner_groups)

          allow(auth).to receive(:get_formatted_traversal_ids_for_groups)
            .with(planner_groups,
              group_ids: [group.id],
              project_ids: [],
              search_level: :group)
            .and_return(%w[9970-457- 9970-123-])

          no_projects = class_double(ApplicationRecord, exists?: false)
          allow(auth).to receive(:get_projects_with_custom_roles)
            .with(guest_projects)
            .and_return(no_projects)

          allow(auth).to receive(:get_groups_with_custom_roles)
            .with(no_groups)
            .and_return(no_groups)
        end

        it 'places scoping filter before archived filter' do
          expect(filter_names(result)).to eq(%w[query_string traversal_ids_for_group meta access_branches])
        end
      end
    end

    describe 'language filter (apply_language_filter)' do
      def query_string_from(payload)
        first_child = payload.dig(:and, :children).first
        first_child.dig(:query_string, :query)
      end

      let_it_be(:project) { create(:project) }

      let(:base_options) do
        {
          features: 'repository',
          current_user: current_user,
          project_id: project.id,
          search_level: :project,
          use_traversal_id_queries: true
        }
      end

      before do
        empty_relation = class_double(ApplicationRecord, exists?: false, pluck_primary_key: [])

        allow(auth).to receive_messages(
          get_groups_for_user: empty_relation,
          get_projects_for_user: empty_relation,
          get_groups_with_custom_roles: empty_relation,
          get_projects_with_custom_roles: empty_relation,
          get_formatted_traversal_ids_for_groups: [],
          get_traversal_ids_for_group: nil
        )
      end

      context 'when no language filter is set' do
        let(:options) { base_options.merge(filters: {}) }

        it 'does not append a lang: atom to the query' do
          expect(query_string_from(result)).not_to include('lang:')
        end
      end

      context 'when a single language is selected' do
        let(:options) { base_options.merge(filters: { language: ['Ruby'] }) }

        it 'appends the lang: atom bare (no parentheses)' do
          expect(query_string_from(result)).to end_with(' lang:Ruby')
        end
      end

      context 'when multiple languages are selected' do
        let(:options) { base_options.merge(filters: { language: %w[Ruby Go] }) }

        it 'appends the languages as an OR clause' do
          expect(query_string_from(result)).to end_with(' (lang:Ruby or lang:Go)')
        end
      end

      context 'when a language name contains a space' do
        let(:options) { base_options.merge(filters: { language: ['Objective C'] }) }

        it 'shell-quotes the language name' do
          expect(query_string_from(result)).to end_with(' lang:"Objective C"')
        end
      end

      describe 'the Unknown language' do
        let(:unknown) { ::Search::Zoekt::SearchResults::UNKNOWN_LANGUAGE }

        context 'when selected on its own' do
          let(:options) do
            base_options.merge(filters: { language: [unknown] }, known_languages: ['Ruby', 'Objective C'])
          end

          it 'excludes every known language instead' do
            expect(query_string_from(result)).to end_with(' (-lang:Ruby -lang:"Objective C")')
          end
        end

        context 'when selected alongside a named language' do
          let(:options) do
            base_options.merge(filters: { language: ['Go', unknown] }, known_languages: %w[Ruby Go])
          end

          it 'ORs the named atom with the complement' do
            expect(query_string_from(result)).to end_with(' (lang:Go or (-lang:Ruby -lang:Go))')
          end
        end

        context 'when no known languages are available to exclude' do
          let(:options) { base_options.merge(filters: { language: [unknown] }, known_languages: []) }

          it 'drops the filter rather than emitting an atom no shard can match' do
            expect(query_string_from(result)).not_to include('lang:')
          end
        end

        context 'when no known languages are available and a named language is also selected' do
          let(:options) { base_options.merge(filters: { language: ['Go', unknown] }, known_languages: []) }

          it 'keeps the named atom and drops only the complement' do
            expect(query_string_from(result)).to end_with(' lang:Go')
          end
        end
      end

      context 'when the language array is empty or contains blank values' do
        let(:options) { base_options.merge(filters: { language: [nil, ''] }) }

        it 'does not append a lang: atom' do
          expect(query_string_from(result)).not_to include('lang:')
        end
      end

      context 'when a language name contains Zoekt-significant characters' do
        {
          'Ruby)' => ' lang:"Ruby)"',
          '(Ruby' => ' lang:"(Ruby"',
          'Ruby or lang:Foo' => ' lang:"Ruby or lang:Foo"',
          'Ruby"Go' => ' lang:"Ruby\\"Go"',
          'back\\slash' => ' lang:"back\\\\slash"'
        }.each do |input, expected_suffix|
          context "with input #{input.inspect}" do
            let(:options) { base_options.merge(filters: { language: [input] }) }

            it 'quotes and escapes the value so it cannot break out of the lang: atom' do
              expect(query_string_from(result)).to end_with(expected_suffix)
            end
          end
        end
      end
    end
  end

  describe 'organization boundaries' do
    include ProjectForksHelper

    using RSpec::Parameterized::TableSyntax

    let_it_be(:organization_a) { create(:organization) }
    let_it_be(:organization_b) { create(:organization) }
    let_it_be(:group_a) { create(:group, organization: organization_a) }
    let_it_be(:group_b) { create(:group, organization: organization_b) }
    let_it_be(:project_a) { create(:project, :private, namespace: group_a) }
    let_it_be(:project_b) { create(:project, :private, namespace: group_b) }
    let_it_be(:member) { create(:user, developer_of: [project_a, project_b]) }
    let_it_be(:admin) { create(:admin) }

    before do
      allow(Search::AuthorizationContext).to receive(:new).and_call_original
    end

    def group_search(group, user, filters: {})
      described_class.build(query: query, options: {
        current_user: user, group_id: group.id, search_level: :group, use_traversal_id_queries: true, filters: filters
      })
    end

    def project_search(project, user)
      described_class.build(query: query, options: {
        current_user: user, project_id: project.id, search_level: :project, use_traversal_id_queries: true
      })
    end

    def indexed_metadata(project)
      task = build(:zoekt_task, project: project)

      ::Search::Zoekt::TaskSerializerService.execute(task, task.node)[:payload][:Metadata]
    end

    # Evaluates a query payload against one repository's metadata, with Ruby regexps standing in for
    # Zoekt's RE2 meta matching. Content atoms always match, so the result shows only whether it's in scope.
    def zoekt_matches?(filter, metadata)
      case filter
      in { and: { children: } } then children.all? { |child| zoekt_matches?(child, metadata) }
      in { or: { children: } } then children.any? { |child| zoekt_matches?(child, metadata) }
      in { not: { child: } } then !zoekt_matches?(child, metadata)
      in { query_string: } then true
      in { repo_ids: } then repo_ids.include?(metadata.fetch(:project_id).to_i)
      in { meta: { key:, value: } } then Regexp.new(value).match?(metadata.fetch(key.to_sym))
      end
    end

    def can_match?(payload, project)
      zoekt_matches?(payload, indexed_metadata(project))
    end

    def scoping_filter(payload)
      payload.dig(:and, :children).find do |child|
        child.dig(:_context, :name).in?(%w[project_id_search traversal_ids_for_group])
      end || raise(ArgumentError, 'payload has no scoping filter')
    end

    # Access filters also narrow non-admin searches to the searched group or project, so checking
    # the whole query alone would pass even with a scoping filter that matches everything.
    def in_scope?(payload, project)
      zoekt_matches?(scoping_filter(payload), indexed_metadata(project))
    end

    context 'with group search' do
      where(:searched_group, :inside_project, :outside_project) do
        ref(:group_a) | ref(:project_a) | ref(:project_b)
        ref(:group_b) | ref(:project_b) | ref(:project_a)
      end

      with_them do
        it 'matches only projects in the searched group', :aggregate_failures do
          payload = group_search(searched_group, member)

          expect(can_match?(payload, inside_project)).to be(true)
          expect(can_match?(payload, outside_project)).to be(false)
          expect(in_scope?(payload, inside_project)).to be(true)
          expect(in_scope?(payload, outside_project)).to be(false)
        end
      end
    end

    context 'with project search' do
      shared_examples 'scoped to the searched project' do
        it 'matches only the searched project', :aggregate_failures do
          payload = project_search(project_a, member)

          expect(scoping_filter(payload)).to have_key(expected_filter_key)
          expect(can_match?(payload, project_a)).to be(true)
          expect(can_match?(payload, project_b)).to be(false)
          expect(in_scope?(payload, project_a)).to be(true)
          expect(in_scope?(payload, project_b)).to be(false)
        end
      end

      context 'when the project ID fits in uint32' do
        let(:expected_filter_key) { :repo_ids }

        it_behaves_like 'scoped to the searched project'
      end

      context 'when the project ID exceeds uint32' do
        let(:expected_filter_key) { :meta }

        before do
          stub_const('::Search::Zoekt::Filters::MAX_32BIT_INTEGER', 0)
        end

        it_behaves_like 'scoped to the searched project'
      end
    end

    context 'with public and internal projects' do
      let_it_be(:public_a) { create(:project, :public, namespace: group_a) }
      let_it_be(:internal_a) { create(:project, :internal, namespace: group_a) }
      let_it_be(:public_b) { create(:project, :public, namespace: group_b) }
      let_it_be(:internal_b) { create(:project, :internal, namespace: group_b) }
      let_it_be(:non_member) { create(:user) }

      where(:user, :project, :expected) do
        nil              | ref(:public_a)   | true
        nil              | ref(:internal_a) | false
        nil              | ref(:public_b)   | false
        nil              | ref(:internal_b) | false
        ref(:non_member) | ref(:public_a)   | true
        ref(:non_member) | ref(:internal_a) | true
        ref(:non_member) | ref(:public_b)   | false
        ref(:non_member) | ref(:internal_b) | false
      end

      with_them do
        it 'matches only visible projects in the searched organization' do
          expect(can_match?(group_search(group_a, user), project)).to be(expected)
        end
      end
    end

    context 'with namespace IDs that share leading digits' do
      it 'does not match a namespace whose ID starts with the group ID', :aggregate_failures,
        :enable_admin_mode do
        payload = group_search(group_a, admin)
        metadata = indexed_metadata(project_b)

        expect(zoekt_matches?(payload, metadata.merge(traversal_ids: "#{group_a.id}-"))).to be(true)
        expect(zoekt_matches?(payload, metadata.merge(traversal_ids: "#{group_a.id}1-"))).to be(false)
      end
    end

    context 'with isolated and non-isolated organizations' do
      let_it_be(:isolated_organization) { create(:organization, :isolated) }
      let_it_be(:isolated_group) { create(:group, organization: isolated_organization) }
      let_it_be(:isolated_project) { create(:project, :private, namespace: isolated_group) }
      let_it_be(:isolated_member) do
        create(:user, organization: isolated_organization, developer_of: isolated_project)
      end

      # Replaces the group and project IDs in scoping and authorization filters, so payloads
      # for different groups compare equal when only their IDs differ.
      def replace_ids(node, ids)
        case node
        when Array then node.map { |child| replace_ids(child, ids) }
        when Hash
          node.to_h do |key, value|
            case key
            when :repo_ids then [key, value.map { |id| ids.fetch(id, id) }]
            when :meta then [key, replace_meta_ids(value, ids)]
            else [key, replace_ids(value, ids)]
            end
          end
        else node
        end
      end

      def replace_meta_ids(meta, ids)
        return meta unless meta[:key].in?(%w[traversal_ids project_id])

        meta.merge(value: meta[:value].gsub(/\d+/) { |id| ids.fetch(id.to_i, id).to_s })
      end

      it 'builds the same group and project search payloads', :aggregate_failures do
        isolated_ids = { isolated_group.id => 'group', isolated_project.id => 'project' }
        other_ids = { group_b.id => 'group', project_b.id => 'project' }
        other_member = create(:user, developer_of: project_b)

        expect(isolated_organization).to be_isolated
        expect(organization_b).not_to be_isolated

        expect(replace_ids(group_search(isolated_group, isolated_member), isolated_ids))
          .to eq(replace_ids(group_search(group_b, other_member), other_ids))
        expect(replace_ids(project_search(isolated_project, isolated_member), isolated_ids))
          .to eq(replace_ids(project_search(project_b, other_member), other_ids))
      end
    end

    context 'with an admin', :enable_admin_mode do
      it 'matches only projects in the searched group', :aggregate_failures do
        payload = group_search(group_a, admin)

        expect(can_match?(payload, project_a)).to be(true)
        expect(can_match?(payload, project_b)).to be(false)
      end
    end

    context 'with a project shared with a group in another organization' do
      let_it_be(:group_member) { create(:user, developer_of: group_a) }

      before_all do
        create(:project_group_link, project: project_b, group: group_a)
      end

      it 'does not match the shared project', :aggregate_failures do
        payload = group_search(group_a, group_member)

        expect(Ability.allowed?(group_member, :read_code, project_b)).to be(true)
        expect(can_match?(payload, project_a)).to be(true)
        expect(can_match?(payload, project_b)).to be(false)
        expect(in_scope?(payload, project_b)).to be(false)
      end
    end

    context 'with a fork in another organization' do
      let(:owner) { create(:user, owner_of: [organization_b, project_a]) }
      let(:fork_group) { create(:group, organization: organization_a, owners: owner) }
      let(:fork) { fork_project(project_a, owner, namespace: fork_group) }

      it 'does not match across the fork network', :aggregate_failures do
        result = Organizations::Transfer::GroupsService.new(
          group: fork.namespace, new_organization: organization_b, current_user: owner
        ).execute

        expect(result).to be_success
        expect(fork.reload).to be_forked
        expect(fork.organization_id).to eq(organization_b.id)

        upstream_search = group_search(group_a, owner, filters: { exclude_forks: false })
        fork_search = group_search(fork_group, owner, filters: { exclude_forks: false })

        expect(can_match?(upstream_search, project_a)).to be(true)
        expect(can_match?(upstream_search, fork)).to be(false)
        expect(can_match?(fork_search, fork)).to be(true)
        expect(can_match?(fork_search, project_a)).to be(false)
        expect(in_scope?(upstream_search, fork)).to be(false)
        expect(in_scope?(fork_search, project_a)).to be(false)
      end
    end

    context 'with a subgroup', :enable_admin_mode do
      let_it_be(:subgroup) { create(:group, parent: group_a) }
      let_it_be(:sibling_subgroup) { create(:group, parent: group_a) }
      let_it_be(:subgroup_project) { create(:project, :private, namespace: subgroup) }
      let_it_be(:sibling_project) { create(:project, :private, namespace: sibling_subgroup) }

      it 'matches only projects in the subgroup', :aggregate_failures do
        payload = group_search(subgroup, admin)

        expect(can_match?(payload, subgroup_project)).to be(true)
        expect(can_match?(payload, sibling_project)).to be(false)
        expect(can_match?(payload, project_a)).to be(false)
      end
    end

    context 'when a group moves to another organization' do
      let(:owner) { create(:user, owner_of: organization_b) }
      let(:moved_group) { create(:group, organization: organization_a, owners: owner) }
      let(:moved_project) { create(:project, :private, namespace: moved_group) }

      it 'builds the same group and project search payloads', :aggregate_failures do
        group_payload = group_search(moved_group, owner)
        project_payload = project_search(moved_project, owner)

        result = Organizations::Transfer::GroupsService.new(
          group: moved_group, new_organization: organization_b, current_user: owner
        ).execute

        expect(result).to be_success
        expect(moved_group.reload.organization_id).to eq(organization_b.id)
        expect(moved_project.reload.organization_id).to eq(organization_b.id)
        expect(group_search(moved_group, owner)).to eq(group_payload)
        expect(project_search(moved_project, owner)).to eq(project_payload)
      end
    end
  end
end
