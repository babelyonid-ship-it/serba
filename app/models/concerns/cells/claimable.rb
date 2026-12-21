# frozen_string_literal: true

module Cells
  module Claimable
    extend ActiveSupport::Concern
    include Gitlab::Utils::StrongMemoize

    CLAIMS_CLAIM = Gitlab::Cells::TopologyService::Types::V1::Claim
    CLAIMS_CLAIM_TYPE = Gitlab::Cells::TopologyService::Types::V1::ClaimType
    CLAIMS_SUBJECT_TYPE = Gitlab::Cells::TopologyService::Claims::V1::Subject::Type
    CLAIMS_SOURCE_TYPE = Gitlab::Cells::TopologyService::Claims::V1::Source::Type

    # Derived from the Claim descriptor so it stays in sync as new claim types are added
    # upstream. Keyed by field number, which intentionally equals the ClaimType integer value.
    # field number (== ClaimType value) => { name:, integer:, message: }
    CLAIM_FIELD_BY_TYPE = CLAIMS_CLAIM.descriptor.to_h do |field|
      [field.number, { name: field.name.to_sym, integer: field.type == :int64, message: field.type == :message }]
    end.freeze

    MissingPrimaryKeyError = Class.new(RuntimeError)
    MissingOrganizationError = Class.new(StandardError)

    BULK_CLAIMS_BATCH_SIZE = 500

    included do
      after_save :cells_claims_save_changes
      before_destroy :cells_claims_destroy_changes

      class_attribute :cells_claims_subject_type, instance_accessor: false
      class_attribute :cells_claims_subject_key, instance_accessor: false
      class_attribute :_cells_claims_organization_key, instance_accessor: false
      class_attribute :cells_claims_source_type, instance_accessor: false
      class_attribute :cells_claims_attributes, instance_accessor: false, default: {}.freeze
      class_attribute :_cells_claims_scope_block, instance_accessor: false
    end

    class_methods do
      def cells_claims_metadata(subject_type:, subject_key:, source_type: nil, organization_key: nil)
        self.cells_claims_subject_type = subject_type
        self.cells_claims_subject_key = subject_key
        self._cells_claims_organization_key = organization_key
        self.cells_claims_source_type = source_type ||
          Gitlab::Cells::TopologyService::Claims::V1::Source::Type
            .const_get("RAILS_TABLE_#{table_name.upcase}", false)
      end

      def cells_claims_scope(&block)
        if block
          self._cells_claims_scope_block = block
          return
        end

        base = _cells_claims_scope_block ? instance_exec(&_cells_claims_scope_block) : all
        preload = cells_claims_organization_preload
        base = base.includes(preload) if preload && cells_claims_organization_id_enabled?

        # Narrowing the SELECT avoids instantiating wide AR rows like users. We skip it when
        # cells_claims_subject_key or cells_claims_organization_key is a Proc because the columns
        # the Proc accesses cannot be statically introspected, so a narrowed SELECT could raise
        # MissingAttributeError at runtime for something like `-> { namespace_id }`. Symbol keys
        # are safe since the accessed column is known and added to the select list. A Proc
        # organization_key only runs while the flag is on, so it keeps the narrowing otherwise.
        return base if cells_claims_subject_key.is_a?(Proc)
        return base if cells_claims_organization_key.is_a?(Proc) && cells_claims_organization_id_enabled?

        base.select(*cells_claims_default_select_columns)
      end

      # Falls back to a key derived from the table's sharding key when the model declares none.
      def cells_claims_organization_key
        _cells_claims_organization_key || cells_claims_derived_organization[:organization_key]
      end

      def cells_claims_organization_id_enabled?
        Feature.enabled?(:cells_claims_organization_id_in_begin_update, :current_request)
      end

      # @note `value:` receives the column value, not the record, so that it also applies to
      #   a previous value from dirty tracking. `if:` still receives the record.
      def cells_claims_attribute(name, type:, feature_flag: nil, value: nil, with: nil, **options)
        if options.key?(:if) && !options[:if].nil? && !options[:if].is_a?(Proc)
          raise ArgumentError,
            "cells_claims_attribute :#{name} `if:` must be a Proc/lambda or nil, got: #{options[:if].class}"
        end

        if !value.nil? && !value.is_a?(Proc)
          raise ArgumentError,
            "cells_claims_attribute :#{name} `value:` must be a Proc/lambda or nil, got: #{value.class}"
        end

        raise ArgumentError, "cells_claims_attribute :#{name} takes `value:` or `with:`, not both" if value && with

        cells_claims_validate_with!(name, type, with)

        self.cells_claims_attributes = cells_claims_attributes
          .merge(name => { type: type, feature_flag: feature_flag, if: options[:if], value: value, with: with })
          .freeze

        register_as_model_with_claims
      end

      # rubocop:disable Gitlab/FeatureFlagKeyDynamic -- need to check against feature flag name dynamically
      def cells_claims_enabled_for_attribute?(attribute_name)
        return false unless Gitlab.config.cell.enabled

        attribute_config = cells_claims_attributes[attribute_name]
        return false unless attribute_config
        return true if attribute_config[:feature_flag].nil?

        Feature.enabled?(attribute_config[:feature_flag], :current_request)
      end
      # rubocop:enable Gitlab/FeatureFlagKeyDynamic

      # Builds the Claim oneof hash for a given ClaimType and value. Shared by the metadata
      # builder and the bulk claims worker so both construct claims identically.
      def cells_claims_claim_hash(type, value)
        field = CLAIM_FIELD_BY_TYPE.fetch(type)
        # Guard against value.to_i silently turning blank/non-numeric input into a valid-looking
        # 0 claim, which would occupy a Topology Service slot for a record that doesn't exist.
        raise ArgumentError, "blank claim value for #{field[:name]}" if value.blank?

        { field[:name] => cells_claims_typed_value(field, value) }
      end
    end

    mattr_reader :models_with_claims, default: Set.new

    # Builds a JSON-serializable Hash for passing through Sidekiq args.
    def build_destroy_metadata_for_worker(attribute_name)
      config = self.class.cells_claims_attributes[attribute_name]
      return unless config
      return unless cells_claims_attribute_claimable?(attribute_name, config)

      value = cells_claims_value(attribute_name, config)

      # 'bucket_type'/'bucket_value' keys are kept for wire compatibility with in-flight
      # Sidekiq jobs; they now feed Claim construction. config[:type] is a ClaimType int.
      {
        'bucket_type' => config[:type],
        # Sidekiq arguments are JSON, so the Hash of a two-column claim gets String keys.
        'bucket_value' => value.is_a?(Hash) ? value.stringify_keys : value.to_s,
        'subject_type' => self.class.cells_claims_subject_type,
        'subject_id' => cells_claims_subject_key,
        'source_type' => self.class.cells_claims_source_type,
        'primary_key' => read_attribute(self.class.primary_key)
      }
    end

    def handle_grpc_error(error)
      case error.code
      when GRPC::Core::StatusCodes::ALREADY_EXISTS
        unique_attribute = unique_attributes.to_sentence(two_words_connector: ' or ')
        error_key = :"#{unique_attribute.parameterize(separator: '_')}_taken"
        return if errors.added?(:base, error_key)

        errors.add(:base, error_key, message: "#{unique_attribute} has already been taken")
      when GRPC::Core::StatusCodes::DEADLINE_EXCEEDED
        errors.add(:base, "Request timed out. Please try again.")
      when GRPC::Core::StatusCodes::NOT_FOUND
        errors.add(:base, "The requested resource does not exist.")
      else
        errors.add(:base, "An error occurred while processing your request")
      end
    end

    # Returns an array of metadata for all currently claimable attributes. Attributes held
    # back by a rollout feature flag are excluded, so verification never writes a claim the
    # live save path would not have written.
    def cells_claims_metadata
      self.class.cells_claims_attributes.filter_map do |attribute, config|
        next unless self.class.cells_claims_enabled_for_attribute?(attribute)
        next unless cells_claims_attribute_claimable?(attribute, config)

        cells_claims_metadata_for(config[:type], cells_claims_value(attribute, config))
      end
    end

    # Returns the claim metadata for a specific attribute, or nil if not claimable
    def cells_claims_metadata_for_attribute(attr_name)
      config = self.class.cells_claims_attributes[attr_name]
      return unless config
      return unless cells_claims_attribute_claimable?(attr_name, config)

      cells_claims_metadata_for(config[:type], cells_claims_value(attr_name, config))
    end

    private

    # Attributes used to build the user-facing error message when a claim
    # already exists in the Topology Service. Defaults to the claimed
    # attributes. Override in the model when the message should reference
    # different attributes, for example when the claimed attribute is an
    # internal id or when associated models claim attributes on its behalf.
    def unique_attributes
      self.class.cells_claims_attributes.keys
    end

    class_methods do
      def register_as_model_with_claims
        Claimable.models_with_claims.add(self)
      end

      # @note A claim type that is a message takes its values from two columns, and no other type does.
      def cells_claims_validate_with!(name, type, with)
        message_claim = CLAIM_FIELD_BY_TYPE.dig(type, :message)

        if message_claim && with.nil?
          raise ArgumentError, "cells_claims_attribute :#{name} needs `with:`, because its claim type is a message"
        end

        return unless with && !message_claim

        raise ArgumentError, "cells_claims_attribute :#{name} takes `with:` only for a claim type that is a message"
      end

      def cells_claims_organization_preload
        cells_claims_derived_organization[:preload] unless _cells_claims_organization_key
      end

      def cells_claims_derived_organization
        return @cells_claims_derived_organization if defined?(@cells_claims_derived_organization)

        @cells_claims_derived_organization = cells_claims_derive_organization_from_sharding_key
      end

      # Only a single sharding key is derived: a key on organizations is the organization_id, and
      # a key on another table resolves through its belongs_to parent, if that parent is itself
      # sharded by organization_id. Anything else must declare organization_key explicitly.
      def cells_claims_derive_organization_from_sharding_key
        sharding_keys = cells_claims_sharding_keys(table_name)
        return {} unless sharding_keys.one?

        column, table = sharding_keys.first
        return { organization_key: column.to_sym } if table == 'organizations'
        return {} unless cells_claims_sharding_keys(table) == { 'organization_id' => 'organizations' }

        parent = reflect_on_all_associations(:belongs_to).find do |reflection|
          !reflection.polymorphic? && reflection.foreign_key.to_s == column && reflection.klass.table_name == table
        end
        return {} unless parent

        association_name = parent.name

        { organization_key: -> { association(association_name).reader&.organization_id }, preload: association_name }
      end

      # Reads the dictionary directly, since not every claimable model is an ApplicationRecord
      # with Organizations::Sharding (for example, Authn::OauthApplication).
      def cells_claims_sharding_keys(table)
        Gitlab::Database::Dictionary.entry(table).sharding_key || {}
      end

      # Called only when subject_key is a Symbol. organization_key may still be a Proc while
      # the flag is off, so it is only selected when it is a Symbol.
      def cells_claims_default_select_columns
        columns = Set.new([primary_key, cells_claims_subject_key.to_s])
        columns << cells_claims_organization_key.to_s if cells_claims_organization_key.is_a?(Symbol)
        columns << 'updated_at' if column_names.include?('updated_at')
        columns.merge(cells_claims_attributes.keys.map(&:to_s))
        columns.merge(cells_claims_attributes.values.filter_map { |config| config[:with]&.to_s })
        columns.to_a
      end

      def cells_claims_typed_value(field, value)
        # A two-column claim. The Hash has String keys when it comes from Sidekiq.
        return value.symbolize_keys.transform_values(&:to_s) if value.is_a?(Hash)
        return value.to_i if field[:integer]

        value.to_s
      end
    end

    def cells_claims_value_for(attribute, value)
      transform = self.class.cells_claims_attributes.dig(attribute, :value)
      transform && !value.nil? ? transform.call(value) : value
    end

    def cells_claims_attribute_claimable?(attribute, config)
      value = cells_claims_value(attribute, config)
      return false if value.blank?
      return true unless config[:if]

      cells_claims_value_condition?(config) ? config[:if].call(self, value) : config[:if].call(self)
    end

    # @note An `if:` lambda that takes the claim value as its second argument can judge any
    #   value, so it can also tell whether the value before a save had a claim.
    def cells_claims_value_condition?(config)
      config[:if]&.arity == 2
    end

    def cells_claims_claimable_before_save?(config, was)
      return true unless cells_claims_value_condition?(config)

      config[:if].call(self, was)
    end

    def cells_claims_save_changes
      transaction_record = ::Cells::TransactionRecord.current_transaction(connection)
      return unless transaction_record

      self.class.cells_claims_attributes.each do |attribute, config|
        next unless self.class.cells_claims_enabled_for_attribute?(attribute)
        next unless cells_claims_saved_change?(attribute, config)

        was, is = cells_claims_saved_change(attribute, config)

        # A `value:` transform can map a changed column onto an unchanged claim. Releasing and
        # re-claiming one value in one lease conflicts with the cell's own pending claim.
        next if was == is

        if was.present? && cells_claims_claimable_before_save?(config, was)
          transaction_record.destroy_record(
            cells_claims_destroy_metadata_for(config[:type], was))
        end

        next unless is.present? && cells_claims_attribute_claimable?(attribute, config)

        transaction_record.create_record(
          cells_claims_metadata_for(config[:type], cells_claims_value_from_readers(attribute, config)))
      end
    end

    def cells_claims_destroy_changes
      transaction_record = ::Cells::TransactionRecord.current_transaction(connection)
      return unless transaction_record

      self.class.cells_claims_attributes.each do |attribute, config|
        next unless self.class.cells_claims_enabled_for_attribute?(attribute)
        next unless cells_claims_attribute_claimable?(attribute, config)

        value = cells_claims_value_from_readers(attribute, config)

        transaction_record.destroy_record(
          cells_claims_destroy_metadata_for(config[:type], value))
      end
    end

    def cells_claims_saved_change?(attribute, config)
      [attribute, config[:with]].compact.any? { |column| saved_change_to_attribute?(column) }
    end

    # @note The first value is the claim before the last save, and the second is the claim after it.
    def cells_claims_saved_change(attribute, config)
      unless config[:with]
        return saved_change_to_attribute(attribute).map { |value| cells_claims_value_for(attribute, value) }
      end

      [
        cells_claims_value_from(attribute, config) { |column| attribute_before_last_save(column) },
        cells_claims_value(attribute, config)
      ]
    end

    def cells_claims_value(attribute, config)
      cells_claims_value_from(attribute, config) { |column| self[column] }
    end

    def cells_claims_value_from_readers(attribute, config)
      cells_claims_value_from(attribute, config) { |column| public_send(column) } # rubocop:disable GitlabSecurity/PublicSend -- developer hard coded
    end

    # @note A two-column claim has a Hash of both values, or nil when either value is blank.
    def cells_claims_value_from(attribute, config)
      second_column = config[:with]
      return cells_claims_value_for(attribute, yield(attribute)) unless second_column

      values = { second_column => yield(second_column), attribute => yield(attribute) }
      values unless values.values.any?(&:blank?)
    end

    def cells_claims_metadata_for(type, value)
      cells_claims_destroy_metadata_for(type, value).merge(organization_id: cells_claims_organization_id)
    end

    # @note Destroys carry no organization_id, so they never resolve a parent that may already be deleted.
    def cells_claims_destroy_metadata_for(type, value)
      cells_claims_default_metadata.merge(claim: self.class.cells_claims_claim_hash(type, value))
    end

    def cells_claims_default_metadata
      rails_primary_key = read_attribute(self.class.primary_key)

      raise MissingPrimaryKeyError unless rails_primary_key

      {
        subject: {
          type: self.class.cells_claims_subject_type,
          id: cells_claims_subject_key
        },
        source: {
          type: self.class.cells_claims_source_type,
          rails_primary_key_id: Serialization.to_bytes(rails_primary_key)
        },
        record: self
      }
    end
    strong_memoize_attr :cells_claims_default_metadata

    def cells_claims_subject_key
      subject_key = self.class.cells_claims_subject_key

      case subject_key
      when Symbol
        read_attribute(subject_key)
      when Proc
        instance_exec(&subject_key)
      else
        raise ArgumentError, "subject_key must be a Symbol or a Proc, but got: #{subject_key.class}"
      end
    end

    # Returns nil when the flag is off, the model has no organization_key, or the key
    # resolves to nil. A nil value keeps the legacy claim path.
    def cells_claims_organization_id
      return unless self.class.cells_claims_organization_id_enabled?

      organization_key = self.class.cells_claims_organization_key
      return unless organization_key

      organization_id =
        case organization_key
        when Symbol
          read_attribute(organization_key)
        when Proc
          instance_exec(&organization_key)
        else
          raise ArgumentError, "organization_key must be a Symbol or a Proc, but got: #{organization_key.class}"
        end

      # The schema keeps every resolved organization non-null, so nil means the parent is missing,
      # for example when a destroy races with deleting the parent.
      if organization_id.nil? && Feature.enabled?(:cells_claims_report_missing_organization, :instance, type: :ops)
        Gitlab::ErrorTracking.track_and_raise_for_dev_exception(
          MissingOrganizationError.new('organization_key resolved to nil'),
          model: self.class.name, record_id: id, feature_category: :cell)
      end

      organization_id
    end
    strong_memoize_attr :cells_claims_organization_id
  end
end
