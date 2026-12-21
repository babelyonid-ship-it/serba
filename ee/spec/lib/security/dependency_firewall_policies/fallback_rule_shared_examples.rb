# frozen_string_literal: true

RSpec.shared_examples 'a rule that applies fallback_behavior' do |needed_cases:, ignored_case:|
  using RSpec::Parameterized::TableSyntax

  def evaluate_with(metadata)
    described_class.new(fallback_rule).evaluate(package, metadata: metadata)
  end

  context 'when the data a rule needs is missing' do
    where(:fallback_case, :setting, :action) do
      needed_cases.product([['allow', :allowed], ['warn', :warned], ['block', :denied]]).map(&:flatten)
    end

    with_them do
      it 'applies the setting with the case as the reason' do
        expect(evaluate_with(fallbacks: { fallback_case => setting })).to eq(action: action, reason: fallback_case)
      end
    end
  end

  it "ignores #{ignored_case}, which it does not need" do
    expect(evaluate_with(fallbacks: { ignored_case => 'block' })).to eq(action: :allowed, reason: :evaluation)
  end

  it 'still denies on known data when the fallback allows' do
    fallbacks = needed_cases.index_with { 'allow' }

    expect(evaluate_with(denying_metadata.merge(fallbacks: fallbacks))).to include(action: :denied, reason: :evaluation)
  end
end
