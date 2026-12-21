# frozen_string_literal: true

module Security
  class DependencyFirewallMonitoredPackage < ::SecApplicationRecord
    include ::Analytics::HasWriteBuffer

    MAX_IDENTIFIER_LENGTH = 512

    InvalidEnumValueError = Class.new(ArgumentError)

    ON_DUPLICATE_MERGE = Arel.sql(
      <<~SQL.squish
        namespace_id = CASE
          WHEN excluded.last_seen_at >= dependency_firewall_monitored_packages.last_seen_at
          THEN excluded.namespace_id
          ELSE dependency_firewall_monitored_packages.namespace_id
        END,
        first_seen_at = LEAST(dependency_firewall_monitored_packages.first_seen_at, excluded.first_seen_at),
        last_seen_at = GREATEST(dependency_firewall_monitored_packages.last_seen_at, excluded.last_seen_at),
        severity = GREATEST(dependency_firewall_monitored_packages.severity, excluded.severity),
        events_count = dependency_firewall_monitored_packages.events_count + excluded.events_count,
        updated_at = now()
      SQL
    ).freeze

    self.write_buffer_options = { class: ::Security::DependencyFirewall::MonitoredPackageWriteBuffer }

    enum :category, { malicious: 0, vulnerability: 1, license: 2 }, prefix: true
    enum :severity, ::Enums::Vulnerability.severity_levels, prefix: true

    validates :project_id, :namespace_id, :category, :first_seen_at, :last_seen_at, :events_count, presence: true
    validates :identifier, presence: true, length: { maximum: MAX_IDENTIFIER_LENGTH }
    validate :severity_only_for_vulnerability

    def self.record!(project_id:, namespace_id:, category:, identifier:, severity: nil, seen_at: Time.current)
      validate_integer!(:project_id, project_id)
      validate_integer!(:namespace_id, namespace_id)
      validate_identifier!(identifier)
      raise ArgumentError, 'seen_at must be a Time' unless seen_at.is_a?(Time)

      write_buffer.add(
        project_id: project_id,
        namespace_id: namespace_id,
        category: category_value!(category),
        identifier: identifier,
        severity: severity_value!(severity, category),
        seen_at: seen_at
      )

      nil
    end

    def self.bulk_upsert!(rows)
      return if rows.empty?

      rows.each { |row| validate_enum_values!(row) }

      upsert_all(rows, unique_by: :i_dep_fw_monitored_packages_unique, on_duplicate: ON_DUPLICATE_MERGE,
        returning: false)

      nil
    end

    def self.counts_by_category(namespace_id)
      where(namespace_id: namespace_id)
        .group(:category)
        .limit(categories.size)
        .pluck(:category, Arel.sql('COUNT(DISTINCT identifier)'), Arel.sql('COUNT(*)'))
        .to_h { |category, packages, rows| [category, { packages: packages, rows: rows }] }
    end

    def self.category_value!(category)
      categories.fetch(category.to_s) { raise ArgumentError, "'#{category}' is not a valid category" }
    end

    def self.validate_enum_values!(row)
      category = row[:category]
      raise InvalidEnumValueError, "'#{category}' is not a valid category" unless valid_enum?(categories, category)

      severity = row[:severity]
      valid_severity = severity.nil? || valid_enum?(severities, severity)
      raise InvalidEnumValueError, "'#{severity}' is not a valid severity" unless valid_severity

      nil
    end

    def self.valid_enum?(mapping, value)
      mapping.key?(value) || mapping.value?(value)
    end

    def self.validate_integer!(name, value)
      raise ArgumentError, "#{name} must be an integer" unless value.is_a?(Integer)

      nil
    end

    def self.validate_identifier!(identifier)
      text = String.new(identifier.to_s, encoding: Encoding::UTF_8)

      raise ArgumentError, 'identifier is not valid UTF-8' unless text.valid_encoding?
      raise ArgumentError, 'identifier must not be blank' if text.blank?

      too_long = text.length > MAX_IDENTIFIER_LENGTH
      raise ArgumentError, "identifier is longer than #{MAX_IDENTIFIER_LENGTH} characters" if too_long
      raise ArgumentError, 'identifier contains a NUL byte' if text.include?("\0")

      nil
    end

    def self.severity_value!(severity, category)
      return if severity.nil?

      value = severities.fetch(severity.to_s) { raise ArgumentError, "'#{severity}' is not a valid severity" }
      return value if category.to_s == 'vulnerability'

      raise ArgumentError, 'severity is only valid for the vulnerability category'
    end
    private_class_method :validate_enum_values!, :valid_enum?, :validate_integer!, :validate_identifier!,
      :severity_value!

    private

    def severity_only_for_vulnerability
      return if severity.nil? || category_vulnerability?

      errors.add(:severity, 'is only valid for the vulnerability category')

      nil
    end
  end
end
