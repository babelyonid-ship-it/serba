# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'unique indexes compatible with Cells', feature_category: :cell do
  # See the compatibility rules in `cells_compatible?` and https://docs.gitlab.com/development/cells/#unique-constraints.
  # Indexes still to convert go in `indexes_with_tracking_issue`, under
  # https://gitlab.com/groups/gitlab-com/gl-infra/-/epics/1774
  let(:allowed_unique_indexes) do
    indexes_with_uuid_from_sharding_key.keys + indexes_with_tracking_issue + indexes_without_tracking_issue
  end

  # Each UUID is a hash that includes the sharding key column it maps to, so no other cell can produce it.
  let(:indexes_with_uuid_from_sharding_key) do
    {
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562078
      'index_sbom_occurrences_on_uuid' => 'project_id',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562096
      'index_vuln_findings_on_uuid_including_vuln_id_1' => 'project_id',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562097
      'index_vulnerability_reads_on_uuid' => 'project_id'
    }
  end

  let(:indexes_with_tracking_issue) do
    [
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562030
      'index_aws_roles_on_role_external_id',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562031
      'index_ci_triggers_on_token_encrypted',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562032
      'index_cluster_agent_tokens_on_token_encrypted',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562037
      'index_gpg_key_subkeys_on_fingerprint',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562038
      'index_gpg_key_subkeys_on_keyid',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562041
      'index_gpg_keys_on_primary_keyid',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562055
      'index_member_roles_on_name_unique',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562058
      'index_oauth_access_grants_on_token',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562059
      'index_oauth_access_tokens_on_refresh_token',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562060
      'index_oauth_access_tokens_on_token',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562062
      'index_oauth_device_grants_on_device_code',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562063
      'index_oauth_device_grants_on_user_code',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562069
      'index_project_aliases_on_name',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562084
      'index_smartcard_identities_on_subject_and_issuer',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562088
      'index_terraform_states_on_uuid',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562089
      'index_user_details_on_phone',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562091
      'index_users_on_email',
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/562100
      'index_workspaces_on_name'
    ]
  end

  # Legacy offenders with no tracking issue yet, under
  # https://gitlab.com/groups/gitlab-com/gl-infra/-/epics/1774. Do not add entries here.
  # Convert them as in db/migrate/20260924125415_update_index_dast_site_token_on_token_on_dast_site_tokens.rb.
  let(:indexes_without_tracking_issue) do
    [
      # gitlab_ci
      'p_ci_builds_token_encrypted_partition_id_idx',
      # gitlab_main_org
      'idx_ai_audit_events_on_cloud_event_id_created_at_unique',
      'index_deploy_tokens_on_token_encrypted',
      'index_design_management_repositories_on_repository_uuid',
      'index_group_wiki_repositories_on_disk_path',
      'index_group_wiki_repositories_on_repository_uuid',
      'index_group_wiki_repository_states_on_group_wiki_repository_id',
      'index_members_on_invite_token',
      'index_namespaces_on_runners_token_encrypted',
      'index_pages_domains_on_domain_and_wildcard',
      'index_personal_access_tokens_on_token_digest',
      'index_pool_repositories_on_repository_uuid',
      'unique_pool_repositories_on_disk_path_and_shard_id',
      'index_project_repositories_on_disk_path',
      'index_project_repositories_on_repository_uuid',
      'index_project_wiki_repositories_on_repository_uuid',
      'index_uniq_projects_on_runners_token',
      'index_uniq_projects_on_runners_token_encrypted',
      'index_slack_workspaces_on_team_id',
      'index_snippet_repositories_on_disk_path',
      'index_snippet_repositories_on_repository_uuid',
      'index_snippet_repository_states_on_snippet_repository_id',
      'idx_vreg_mvn_cache_remote_entry_states_on_entry_iid',
      # gitlab_main_user
      'index_atlassian_identities_on_extern_uid',
      'idx_mobile_push_subscriptions_on_token_digest_and_environment',
      'index_oauth_consents_on_consent_challenge',
      'unique_index_for_credit_card_validation_payment_method_xid',
      'index_webauthn_registrations_on_credential_xid',
      # gitlab_sec
      'index_sec_finding_enrichments_on_finding_and_cve'
    ]
  end

  let_it_be(:unique_index_class) { Struct.new(:table_name, :name, :columns, :cluster_unique_columns) }

  let(:claimed_columns) do
    Cells::Claimable.models_with_claims.flat_map do |model|
      model.cells_claims_attributes.keys.map { |attribute| "#{model.table_name}.#{attribute}" }
    end.to_set
  end

  let_it_be(:unique_indexes) do
    indexes = []

    Gitlab::Database::EachDatabase.each_connection(include_shared: false) do |connection, _name|
      schemas = Gitlab::Database.gitlab_schemas_for_connection(connection)

      connection.tables.each do |table_name|
        next unless schemas.include?(Gitlab::Database::GitlabSchema.table_schema!(table_name))
        next if Gitlab::Database::PostgresPartition.partition_exists?(table_name)

        connection.indexes(table_name).select(&:unique).each do |index|
          indexes << build_unique_index(connection, table_name, index)
        end
      end
    end

    indexes
  end

  def build_unique_index(connection, table_name, index)
    columns = index_columns(connection, table_name, index)
    cluster_unique_columns =
      (sequence_reference_columns(connection, table_name) + database_uuid_columns(connection, table_name)) & columns

    unique_index_class.new(table_name, index.name, columns, cluster_unique_columns)
  end

  # @note The database picks the value, so no user or external system can repeat it in another cell.
  def database_uuid_columns(connection, table_name)
    connection.columns(table_name).filter_map do |column|
      column.name if column.default_function == 'gen_random_uuid_v7()'
    end
  end

  # @note Ids come from the cluster-wide Sequence Service, so a referenced `id` lives in exactly one cell.
  def sequence_reference_columns(connection, table_name)
    loose_foreign_keys = Gitlab::Database::LooseForeignKeys.definitions.select do |definition|
      definition.from_table == table_name
    end

    foreign_key_columns = (connection.foreign_keys(table_name) + loose_foreign_keys).flat_map do |foreign_key|
      to_schema = Gitlab::Database::GitlabSchema.table_schema!(foreign_key.to_table)
      next [] unless Gitlab::Database::GitlabSchema.require_sharding_key?(to_schema)

      Array(foreign_key.column).zip(Array(foreign_key.primary_key)).filter_map do |column, primary_key|
        column if primary_key == 'id'
      end
    end

    foreign_key_columns + polymorphic_foreign_key_columns(table_name)
  end

  # @note A polymorphic association has no database foreign key, but its column still holds a sequence-backed `id`.
  def polymorphic_foreign_key_columns(table_name)
    models = Array(Gitlab::Database::Dictionary.entry(table_name)&.classes).filter_map(&:safe_constantize)

    models.flat_map do |model|
      model.reflect_on_all_associations(:belongs_to)
        .select { |assoc| assoc.polymorphic? && assoc.options[:primary_key].nil? }
        .map { |assoc| assoc.foreign_key.to_s }
    end
  end

  def index_columns(connection, table_name, index)
    return index.columns if index.columns.is_a?(Array)

    table_columns = connection.columns(table_name).map(&:name)
    index.columns.scan(/[a-z_][a-z0-9_]*/i).uniq & table_columns
  end

  def sharding_key_columns_for(table_name)
    Gitlab::Database::Dictionary.entry(table_name)&.sharding_key&.keys.to_a
  end

  def cells_compatible?(unique_index)
    table_name = unique_index.table_name
    schema = Gitlab::Database::GitlabSchema.table_schema!(table_name)
    return true unless Gitlab::Database::GitlabSchema.require_sharding_key?(schema)

    columns = unique_index.columns
    return false if columns.empty?
    return true if columns.include?('id')
    return true if columns.intersect?(sharding_key_columns_for(table_name))
    return true if columns.intersect?(unique_index.cluster_unique_columns.to_a)

    columns.all? { |column| claimed_columns.include?("#{table_name}.#{column}") }
  end

  def failure_message_for(unique_index)
    table_name = unique_index.table_name
    schema = Gitlab::Database::GitlabSchema.table_schema!(table_name)
    sharding_key = sharding_key_columns_for(table_name)
    sharding_key = sharding_key.any? ? sharding_key.join(', ') : 'none defined'
    spec_path = Pathname.new(__FILE__).relative_path_from(Rails.root)

    <<~MSG
      Found unique index '#{unique_index.name}' on table '#{table_name}' that is incompatible with Cells architecture.
      (gitlab_schema: #{schema}, sharding key: #{sharding_key})

      With multiple cells, each with its own database, this unique constraint cannot be enforced globally.

      You have four options:
      1. Scope the index to include the sharding key (for example `project_id`) as one of the columns.
         A foreign key or loose foreign key column to the `id` of a table in a schema that requires a sharding key also works,
         as does the foreign key column of a polymorphic `belongs_to` association.
         A UUID column whose default is `gen_random_uuid_v7()` also works, if the application never sets it.
         An index that already includes the table's own `id`, such as `(id, partition_id)`, also passes,
         but do not append `id` to make this spec pass: that removes the uniqueness of the other columns.
      2. Use the Claim service for global uniqueness (rare cases only).
         See https://docs.gitlab.com/development/cells/claims/
      3. If the indexed column is a UUID that hashes the sharding key, add the index to
         `indexes_with_uuid_from_sharding_key` in #{spec_path}.
      4. Defer this index until after Protocells, by adding its name to `indexes_with_tracking_issue` in
         #{spec_path} with a link to its tracking issue.
         Only use this for high-entropy columns like tokens or UUIDs.

      See https://docs.gitlab.com/development/cells/#unique-constraints for more details.
      Topology Service: https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/cells/topology_service/
      Tracking epic: https://gitlab.com/groups/gitlab-com/gl-infra/-/epics/1774
    MSG
  end

  it 'only has allowed unique indexes', :aggregate_failures, :eager_load do
    unique_indexes.each do |unique_index|
      next if cells_compatible?(unique_index)

      expect(allowed_unique_indexes).to include(unique_index.name), failure_message_for(unique_index)
    end
  end

  it 'does not allow indexes that are now compatible', :aggregate_failures, :eager_load do
    unique_indexes.each do |unique_index|
      next unless allowed_unique_indexes.include?(unique_index.name)

      expect(cells_compatible?(unique_index)).to be(false),
        "`#{unique_index.name}` on `#{unique_index.table_name}` is now compatible with Cells. " \
          "You must remove this entry from its allowlist in this spec."
    end
  end

  it 'only allows existing unique indexes in the allowed list', :aggregate_failures do
    existing_names = unique_indexes.map(&:name)

    allowed_unique_indexes.each do |name|
      expect(existing_names).to include(name),
        "`#{name}` is no longer a unique index. " \
          "You must remove this entry from its allowlist in this spec."
    end
  end

  it 'keeps the column each UUID hashes in its table sharding key', :aggregate_failures do
    indexes_with_uuid_from_sharding_key.each do |name, column|
      table_name = unique_indexes.find { |index| index.name == name }&.table_name
      next unless table_name

      expect(sharding_key_columns_for(table_name)).to include(column),
        "`#{name}` is allowed because its UUID hashes `#{column}`, which is no longer the sharding key " \
          "of `#{table_name}`. Move the index to `indexes_with_tracking_issue`."
    end
  end

  describe 'compatibility check' do
    let(:connection) { ApplicationRecord.connection }
    let(:table_name) { '_test_gitlab_main_org_unique_index_checks' }
    let(:claimed_columns) { Set["#{table_name}.token"] }
    let(:sharding_key) { { 'project_id' => 'projects' } }
    let(:classes) { [] }

    before do
      connection.create_table(table_name) do |t|
        t.bigint :project_id
        t.text :token
        t.text :name
      end

      entry = instance_double(Gitlab::Database::Dictionary::Entry, sharding_key: sharding_key, classes: classes)
      allow(Gitlab::Database::Dictionary).to receive(:entry).and_call_original
      allow(Gitlab::Database::Dictionary).to receive(:entry).with(table_name).and_return(entry)
    end

    def unique_index_on(columns, **options)
      connection.add_index(table_name, columns, name: 'index_unique_index_checks', unique: true, **options)
      index = connection.indexes(table_name).find { |i| i.name == 'index_unique_index_checks' }

      build_unique_index(connection, table_name, index)
    end

    it 'flags a unique index without a sharding key or claim' do
      expect(cells_compatible?(unique_index_on(:name))).to be(false)
    end

    it 'flags a partial unique index without a sharding key or claim' do
      expect(cells_compatible?(unique_index_on(:name, where: 'name IS NOT NULL'))).to be(false)
    end

    it 'flags an expression index it cannot map to columns' do
      expect(cells_compatible?(unique_index_on('(true)'))).to be(false)
    end

    it "passes a unique index that includes the table's own id" do
      expect(cells_compatible?(unique_index_on(%i[id name]))).to be(true)
    end

    context 'when the table schema does not require a sharding key' do
      before do
        allow(Gitlab::Database::GitlabSchema).to receive(:table_schema!).and_call_original
        allow(Gitlab::Database::GitlabSchema).to receive(:table_schema!).with(table_name)
          .and_return(:gitlab_main_cell_local)
      end

      it 'passes a unique index without a sharding key or claim' do
        expect(cells_compatible?(unique_index_on(:name))).to be(true)
      end
    end

    it 'passes a unique index that includes a sharding key column' do
      expect(cells_compatible?(unique_index_on(%i[name project_id]))).to be(true)
    end

    it 'passes an expression index that includes a sharding key column' do
      expect(cells_compatible?(unique_index_on('lower(name), project_id'))).to be(true)
    end

    it 'passes a unique index whose columns are all claimed' do
      expect(cells_compatible?(unique_index_on(:token))).to be(true)
    end

    it 'flags a unique index when only some columns are claimed' do
      expect(cells_compatible?(unique_index_on(%i[token name]))).to be(false)
    end

    context 'with a polymorphic association' do
      before do
        connection.add_column(table_name, :target_type, :text)
        connection.add_column(table_name, :target_id, :bigint)
      end

      context 'when a model declares the association' do
        let(:classes) { ['UniqueIndexCheckRecord'] }
        let(:association_options) { {} }

        before do
          test_table = table_name
          options = association_options
          stub_const('UniqueIndexCheckRecord', Class.new(ApplicationRecord) do
            self.table_name = test_table
            belongs_to :target, polymorphic: true, **options
          end)
        end

        it 'passes a unique index that includes the polymorphic foreign key' do
          expect(cells_compatible?(unique_index_on(%i[target_type target_id]))).to be(true)
        end

        context 'when the association points at a key other than id' do
          let(:association_options) { { primary_key: :ref } }

          it 'flags the unique index' do
            expect(cells_compatible?(unique_index_on(%i[target_type target_id]))).to be(false)
          end
        end
      end

      it 'flags the unique index when no model declares the association' do
        expect(cells_compatible?(unique_index_on(%i[target_type target_id]))).to be(false)
      end
    end

    context 'with a UUID column the database generates' do
      before do
        connection.execute("ALTER TABLE #{table_name} ADD COLUMN uuid uuid DEFAULT gen_random_uuid_v7()")
      end

      it 'passes a unique index that includes the column' do
        expect(cells_compatible?(unique_index_on(%i[uuid]))).to be(true)
      end
    end

    it 'flags a unique index on a UUID column the application fills' do
      connection.add_column(table_name, :uuid, :uuid)

      expect(cells_compatible?(unique_index_on(%i[uuid]))).to be(false)
    end

    context 'with a foreign key column' do
      let(:referenced_table) { '_test_gitlab_main_org_unique_index_targets' }
      let(:referenced_schema) { :gitlab_main_org }

      before do
        connection.create_table(referenced_table)
        connection.add_column(table_name, :target_id, :bigint)
        connection.add_foreign_key(table_name, referenced_table, column: :target_id)
        allow(Gitlab::Database::GitlabSchema).to receive(:table_schema!).and_call_original
        allow(Gitlab::Database::GitlabSchema).to receive(:table_schema!).with(referenced_table)
          .and_return(referenced_schema)
      end

      it 'passes a unique index that includes a foreign key to the id of a sharding key table' do
        expect(cells_compatible?(unique_index_on(%i[name target_id]))).to be(true)
      end

      it 'passes a unique index that includes a loose foreign key to the id of a sharding key table' do
        connection.remove_foreign_key(table_name, column: :target_id)
        loose_foreign_key = ActiveRecord::ConnectionAdapters::ForeignKeyDefinition.new(
          table_name, referenced_table, column: 'target_id'
        )
        allow(Gitlab::Database::LooseForeignKeys).to receive(:definitions).and_return([loose_foreign_key])

        expect(cells_compatible?(unique_index_on(%i[name target_id]))).to be(true)
      end

      it 'flags a unique index when the foreign key does not point to the id' do
        connection.execute("ALTER TABLE #{referenced_table} ADD COLUMN ref bigint UNIQUE")
        connection.remove_foreign_key(table_name, column: :target_id)
        connection.add_foreign_key(table_name, referenced_table, column: :target_id, primary_key: :ref)

        expect(cells_compatible?(unique_index_on(%i[name target_id]))).to be(false)
      end

      context 'when the referenced table does not require a sharding key' do
        let(:referenced_schema) { :gitlab_main_cell_local }

        it 'flags the unique index' do
          expect(cells_compatible?(unique_index_on(%i[name target_id]))).to be(false)
        end
      end
    end

    context 'when the table has no sharding key yet' do
      let(:sharding_key) { nil }

      it 'flags a unique index that is not claimed' do
        expect(cells_compatible?(unique_index_on(:name))).to be(false)
      end
    end
  end
end
