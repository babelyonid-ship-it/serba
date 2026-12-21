# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::SidekiqMiddleware::DataContext::Server, feature_category: :organization do
  let_it_be(:isolated_organization) { create(:organization, :isolated) }
  let_it_be(:organization) { create(:organization) }
  let_it_be(:user) { create(:user, organization: organization) }

  let(:job_key) { 'meta.data_context_organization_id' }

  let(:test_worker) do
    Class.new do
      def self.name
        "TestWorker"
      end

      include ApplicationWorker

      cattr_accessor(:data_context_type) { nil }
      cattr_accessor(:data_context_entity) { nil }
      cattr_accessor(:project_sql) { nil }

      def perform(enqueue_nested_job = false)
        self.class.data_context_type = Current.data_context&.type
        self.class.data_context_entity = Current.data_context&.context
        self.class.project_sql = Gitlab::Organizations::Isolation.allow_query_scoping { Project.all.to_sql }

        self.class.perform_async if enqueue_nested_job
      end
    end
  end

  before do
    stub_const("TestWorker", test_worker)
  end

  around do |example|
    with_sidekiq_server_middleware do |chain|
      chain.add ::Labkit::Middleware::Sidekiq::Server
      chain.add described_class
      Sidekiq::Testing.fake! { example.run }
    end
  end

  # @note The job runs outside the context of its caller, so it only sees what its payload carries.
  def enqueue_with_data_context(data_context, *args)
    Gitlab::ApplicationContext.with_context(data_context: data_context) do
      TestWorker.perform_async(*args)
    end
  end

  describe '#call' do
    context 'when the caller has an organization data context' do
      let(:data_context) { Gitlab::Current::DataContext.new(organization: isolated_organization) }

      it 'runs the job with the organization data context', :aggregate_failures do
        enqueue_with_data_context(data_context)

        expect(TestWorker.jobs.last).to include(job_key => isolated_organization.id)

        TestWorker.drain

        expect(TestWorker.data_context_type).to eq(:organization)
        expect(TestWorker.data_context_entity).to eq(isolated_organization)
      end

      it 'scopes queries that opt in to query scoping' do
        enqueue_with_data_context(data_context)
        TestWorker.drain

        expect(TestWorker.project_sql).to include(%("projects"."organization_id" = #{isolated_organization.id}))
      end

      it 'passes the data context on to jobs that the job enqueues', :aggregate_failures do
        enqueue_with_data_context(data_context, true)
        TestWorker.perform_one

        expect(TestWorker.jobs.size).to eq(1)
        expect(TestWorker.jobs.last).to include(job_key => isolated_organization.id)
      end

      context 'when the organization is no longer isolated' do
        it 'runs the job without a boundary', :aggregate_failures do
          enqueue_with_data_context(data_context)
          TestWorker.jobs.last[job_key] = organization.id
          TestWorker.drain

          expect(TestWorker.data_context_type).to eq(:nil)
          expect(TestWorker.project_sql).not_to include('WHERE')
        end

        it 'does not pass the data context on to jobs that the job enqueues', :aggregate_failures do
          enqueue_with_data_context(data_context, true)
          TestWorker.jobs.last[job_key] = organization.id
          TestWorker.perform_one

          expect(TestWorker.jobs.size).to eq(1)
          expect(TestWorker.jobs.last[job_key]).to be_nil
        end
      end

      context 'when the organization does not exist' do
        it 'skips the job' do
          enqueue_with_data_context(data_context)
          TestWorker.jobs.last[job_key] = non_existing_record_id

          expect { TestWorker.drain }.to raise_error(Sidekiq::JobRetry::Skip)
        end
      end
    end

    context 'when the caller has a user data context' do
      it 'runs the job without a data context', :aggregate_failures do
        enqueue_with_data_context(Gitlab::Current::DataContext.new(user: user))

        expect(TestWorker.jobs.last[job_key]).to be_nil

        TestWorker.drain

        expect(TestWorker.data_context_type).to be_nil
      end
    end

    context 'when the caller has no data context' do
      it 'runs the job without a data context' do
        Gitlab::ApplicationContext.with_context({}) do
          TestWorker.perform_async
        end
        TestWorker.drain

        expect(TestWorker.data_context_type).to be_nil
      end
    end
  end
end
