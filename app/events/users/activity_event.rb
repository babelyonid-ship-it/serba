# frozen_string_literal: true

module Users
  class ActivityEvent < ::Gitlab::EventStore::Event
    def self.build(user:, resource_parent:)
      root_namespace = resource_parent.root_ancestor

      new(data: {
        user_id: user.id,
        namespace_id: root_namespace.id,
        namespace_type: root_namespace.type
      })
    end

    def schema
      {
        'type' => 'object',
        'required' => %w[user_id namespace_id],
        'properties' => {
          'user_id' => { 'type' => 'integer' },
          'namespace_id' => { 'type' => 'integer' },
          'namespace_type' => { 'type' => 'string' }
        }
      }
    end
  end
end
