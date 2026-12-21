# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CodeReview::Observability, feature_category: :dap_code_review do
  let(:user) { build_stubbed(:user) }
  let(:project) { build_stubbed(:project, organization: build_stubbed(:organization)) }
  let(:merge_request) { build_stubbed(:merge_request, source_project: project) }

  let(:host_class) do
    Class.new do
      include Ai::DuoWorkflows::CodeReview::Observability

      attr_reader :user, :merge_request

      def initialize(user, merge_request)
        @user = user
        @merge_request = merge_request
      end

      public :log_review_merge_request_event
    end
  end

  subject(:observer) { host_class.new(user, merge_request) }

  describe '#log_review_merge_request_event' do
    context 'when duo_code_review_response_logging is enabled' do
      it 'logs the attributes with the unit primitive and the organization ID' do
        expect(Gitlab::AppLogger).to receive(:info).with({
          message: 'a message',
          unit_primitive: 'review_merge_request',
          Labkit::Fields::GL_ORGANIZATION_ID => project.organization_id
        })

        observer.log_review_merge_request_event(message: 'a message')
      end
    end

    context 'when duo_code_review_response_logging is disabled' do
      before do
        stub_feature_flags(duo_code_review_response_logging: false)
      end

      it 'does not log' do
        expect(Gitlab::AppLogger).not_to receive(:info)

        observer.log_review_merge_request_event(message: 'a message')
      end
    end
  end
end
