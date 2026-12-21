# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'tanuki_emoji rake tasks', :silence_stdout, feature_category: :team_planning do
  before do
    Rake.application.rake_require 'tasks/tanuki_emoji'
  end

  describe 'tanuki_emoji:skin_tones' do
    let(:skin_tones_path) { Rails.root.join('fixtures/emojis/skin_tones.json').to_s }
    let(:handle) { StringIO.new }

    it 'writes the skin tone mapping fixture' do
      allow(File).to receive(:open).and_call_original
      allow(File).to receive(:open).with(skin_tones_path, 'w').and_yield(handle)

      run_rake_task('tanuki_emoji:skin_tones')

      expect(handle.string).to eq("#{Gitlab::Json.pretty_generate(Gitlab::Emoji::SkinTones.to_h)}\n")
    end
  end

  describe 'tanuki_emoji:aliases' do
    let(:aliases_path) { Rails.root.join('fixtures/emojis/aliases.json').to_s }
    let(:handle) { StringIO.new }
    let(:emoji) { TanukiEmoji.find_by_alpha_code('smile') }

    it 'writes the aliases and ASCII aliases of each emoji' do
      allow(TanukiEmoji.index).to receive(:all).and_return([emoji])
      allow(File).to receive(:open).and_call_original
      allow(File).to receive(:open).with(aliases_path, 'w').and_yield(handle)

      run_rake_task('tanuki_emoji:aliases')

      expect(Gitlab::Json::SafeParser.parse(handle.string)).to eq(
        'grinning_face_with_smiling_eyes' => 'smile',
        ':) ' => 'smile'
      )
    end
  end

  describe 'tanuki_emoji:import' do
    it 'creates the emoji directory with mode 0700' do
      allow(FileUtils).to receive(:rm_rf)
      allow(TanukiEmoji.index).to receive(:all).and_return([])

      expect(FileUtils).to receive(:mkdir_p).with(Gitlab::Emoji.emoji_public_absolute_path, mode: 0o700)

      run_rake_task('tanuki_emoji:import')
    end
  end
end
