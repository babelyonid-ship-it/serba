# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Chat::Responder::Base do
  # rubocop:disable RSpec/VerifiedDoubleReference -- fast_spec_helper does not load Rails models
  let(:project) { instance_double('Project') }
  let(:pipeline) { instance_double('Ci::Pipeline', project: project) }
  let(:build) { instance_double('Ci::Build', pipeline: pipeline) }
  # rubocop:enable RSpec/VerifiedDoubleReference

  let(:responder) { described_class.new(build) }

  describe '#pipeline' do
    it 'returns the pipeline' do
      expect(responder.pipeline).to eq(pipeline)
    end
  end

  describe '#project' do
    it 'returns the project' do
      expect(responder.project).to eq(project)
    end
  end

  describe '#success' do
    it 'raises NotImplementedError' do
      expect { responder.success }.to raise_error(NotImplementedError)
    end
  end

  describe '#failure' do
    it 'raises NotImplementedError' do
      expect { responder.failure }.to raise_error(NotImplementedError)
    end
  end

  describe '#send_response' do
    it 'raises NotImplementedError' do
      expect { responder.send_response('hello') }
        .to raise_error(NotImplementedError)
    end
  end

  describe '#scheduled_output' do
    it 'raises NotImplementedError' do
      expect { responder.scheduled_output }
        .to raise_error(NotImplementedError)
    end
  end
end
