# frozen_string_literal: true

module Security
  class DependencyFirewallNamespaceMonitorStat < ::SecApplicationRecord
    include ::Analytics::HasWriteBuffer

    self.write_buffer_options = { class: ::Security::DependencyFirewall::NamespaceMonitorStatWriteBuffer }

    validates :namespace_id, presence: true

    def self.increment!(namespace_id:, category:)
      raise ArgumentError, 'namespace_id must be an integer' unless namespace_id.is_a?(Integer)

      category_value = DependencyFirewallMonitoredPackage.category_value!(category)

      write_buffer.add(namespace_id: namespace_id, category: category_value)

      nil
    end

    def self.delete_for_namespace(namespace_id)
      where(namespace_id: namespace_id).delete_all
    end
  end
end
