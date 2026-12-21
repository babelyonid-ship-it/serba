# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Integrations::SlackVoiceClips, feature_category: :integrations do
  def clip(status: 'complete', content: 'please open an issue', has_more: false, subtype: 'slack_audio')
    {
      'id' => 'F0123ABCDEF',
      'subtype' => subtype,
      'transcription' => { 'status' => status, 'preview' => { 'content' => content, 'has_more' => has_more } }
    }
  end

  def message(*files)
    { 'text' => '', 'files' => files }
  end

  describe '.any?' do
    it 'is true for audio and video clips', :aggregate_failures do
      expect(described_class.any?(message(clip))).to be(true)
      expect(described_class.any?(message(clip(subtype: 'slack_video')))).to be(true)
    end

    it 'is false for other files and for messages without files', :aggregate_failures do
      expect(described_class.any?(message({ 'name' => 'trace.log' }))).to be(false)
      expect(described_class.any?({ 'text' => 'hello' })).to be(false)
      expect(described_class.any?({ 'files' => ['not a file'] })).to be(false)
    end

    it 'accepts a message with indifferent access' do
      expect(described_class.any?(message(clip).with_indifferent_access)).to be(true)
    end
  end

  describe '.pending?' do
    using RSpec::Parameterized::TableSyntax

    where(:status, :pending) do
      'processing' | true
      'queued'     | true
      'complete'   | false
      'failed'     | false
      'fatal'      | false
      nil          | true
    end

    with_them do
      it { expect(described_class.pending?(message(clip(status: status)))).to be(pending) }
    end

    it 'is false for a clip without a transcription, which Slack will not transcribe' do
      expect(described_class.pending?(message(clip.except('transcription')))).to be(false)
    end

    it 'is false for a clip Slack cannot transcribe in its region or language' do
      unsupported = clip(status: 'processing').merge('is_transcription_region_supported' => false)

      expect(described_class.pending?(message(unsupported))).to be(false)
    end

    it 'is false for a message without clips' do
      expect(described_class.pending?({ 'text' => 'hello' })).to be(false)
    end
  end

  describe '.clips' do
    it 'returns each clip in order, with its transcript when Slack finished one' do
      clips = described_class.clips(
        message(clip(content: ' first '), clip(status: 'processing'), clip(content: 'second', has_more: true))
      )

      expect(clips.map(&:to_h)).to eq([
        { file_id: 'F0123ABCDEF', transcript: 'first', truncated: false, processing: false },
        { file_id: 'F0123ABCDEF', transcript: nil, truncated: false, processing: true },
        { file_id: 'F0123ABCDEF', transcript: 'second', truncated: true, processing: false }
      ])
    end

    it 'marks only a clip Slack is still transcribing as processing', :aggregate_failures do
      expect(described_class.clips(message(clip(status: 'fatal'))).map(&:processing)).to eq([false])
      expect(described_class.clips(message(clip.except('transcription'))).map(&:processing)).to eq([false])
      expect(described_class.clips(message(clip(status: 'processing').merge(
        'is_transcription_region_supported' => false
      ))).map(&:processing)).to eq([false])
    end

    it 'has no transcript for a clip without transcript text', :aggregate_failures do
      expect(described_class.clips(message(clip(content: '  '))).map(&:transcript)).to eq([nil])
      expect(described_class.clips(message(clip.except('transcription'))).map(&:transcript)).to eq([nil])
    end

    it 'skips files that are not clips' do
      expect(described_class.clips(message({ 'name' => 'trace.log' }))).to be_empty
    end

    it 'drops a file ID that is not in Slack\'s format' do
      expect(described_class.clips(message(clip.merge('id' => 'F1"/>'))).map(&:file_id)).to eq([nil])
    end
  end
end
