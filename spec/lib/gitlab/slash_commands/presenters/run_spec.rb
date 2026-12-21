# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::SlashCommands::Presenters::Run do
  let(:presenter) { described_class.new }

  describe '#present' do
    context 'when no builds are present' do
      it 'returns an error' do
        builds = instance_double(ActiveRecord::Relation, take: nil)
        pipeline = instance_double(Ci::Pipeline, builds: builds)

        expect(presenter)
          .to receive(:unsupported_chat_service)

        presenter.present(pipeline)
      end
    end

    context 'when a responder could be found' do
      it 'returns the output for a scheduled pipeline' do
        responder = instance_double(Gitlab::Chat::Responder::Slack, scheduled_output: 'hello')
        build = instance_double(Ci::Build)
        builds = instance_double(ActiveRecord::Relation, take: build)
        pipeline = instance_double(Ci::Pipeline, builds: builds)

        allow(Gitlab::Chat::Responder)
          .to receive(:responder_for)
          .with(build)
          .and_return(responder)

        expect(presenter)
          .to receive(:in_channel_response)
          .with('hello')

        presenter.present(pipeline)
      end

      it 'keeps an ephemeral response from the responder' do
        responder = instance_double(
          Gitlab::Chat::Responder::Slack,
          scheduled_output: { response_type: :ephemeral, text: 'Running' }
        )
        build = instance_double(Ci::Build)
        builds = instance_double(ActiveRecord::Relation, take: build)
        pipeline = instance_double(Ci::Pipeline, builds: builds)

        allow(Gitlab::Chat::Responder).to receive(:responder_for).with(build).and_return(responder)

        expect(presenter.present(pipeline)).to include(response_type: :ephemeral, text: 'Running')
      end
    end

    context 'when a responder could not be found' do
      it 'returns an error' do
        build = instance_double(Ci::Build)
        builds = instance_double(ActiveRecord::Relation, take: build)
        pipeline = instance_double(Ci::Pipeline, builds: builds)

        allow(Gitlab::Chat::Responder)
          .to receive(:responder_for)
          .with(build)
          .and_return(nil)

        expect(presenter)
          .to receive(:unsupported_chat_service)

        presenter.present(pipeline)
      end
    end
  end

  describe '#unsupported_chat_service' do
    it 'returns an ephemeral response' do
      expect(presenter)
        .to receive(:ephemeral_response)
        .with(text: /Sorry, this chat service is currently not supported/)

      presenter.unsupported_chat_service
    end
  end

  describe '#failed_to_schedule' do
    it 'returns an ephemeral response' do
      expect(presenter)
        .to receive(:ephemeral_response)
        .with(text: /The command could not be scheduled/)

      presenter.failed_to_schedule('foo')
    end
  end
end
