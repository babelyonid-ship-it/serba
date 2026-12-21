# frozen_string_literal: true

module Gitlab
  module SidekiqMiddleware
    module DataContext
      class Server
        include Sidekiq::ServerMiddleware

        def call(_worker, _job, _queue)
          organization_id = Gitlab::ApplicationContext.current_context_attribute(:data_context_organization_id)

          if organization_id
            organization = ::Organizations::Organization.find_by_id_with_isolation_record(organization_id)
            raise Sidekiq::JobRetry::Skip unless organization

            ::Current.data_context = ::Gitlab::Current::DataContext.new(organization: organization)
          end

          yield
        end
      end
    end
  end
end
