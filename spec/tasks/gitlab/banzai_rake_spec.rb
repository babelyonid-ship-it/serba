# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'gitlab:banzai:render rake task', feature_category: :markdown do
  before(:all) do
    Rake.application.rake_require 'tasks/gitlab/banzai'
  end

  it 'renders the lines read until the end of input' do
    allow(Readline).to receive(:readline).with('', true).and_return('**bold**', 'text', nil)
    allow(MarkupHelper).to receive(:markdown)
      .with("**bold**\ntext", { pipeline: :full, project: nil })
      .and_return('<p>rendered&#x000A;html</p>')

    expect { run_rake_task('gitlab:banzai:render') }.to output(%r{<p>rendered\nhtml</p>}).to_stdout
  end
end
