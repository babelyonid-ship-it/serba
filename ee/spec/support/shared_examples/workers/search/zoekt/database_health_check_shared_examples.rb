# frozen_string_literal: true

RSpec.shared_examples 'a Zoekt worker deferring on autovacuum of' do |tables, delay_by: 10.minutes|
  it 'defers only on the tables it writes' do
    expect(described_class.database_health_check_attrs).to include(
      gitlab_schema: :gitlab_main, tables: tables, delay_by: delay_by
    )
  end
end

RSpec.shared_examples 'a Zoekt worker skipping the WAL health indicator' do |feature_flag|
  it 'defers on every indicator except WriteAheadLog' do
    expect(described_class.database_health_check_attrs)
      .to include(indicators: Search::Zoekt::SkipWalHealthIndicator::INDICATORS)
  end

  context "when #{feature_flag} is disabled" do
    before do
      stub_feature_flags(feature_flag => false)
    end

    it 'defers on the default indicators' do
      expect(described_class.database_health_check_attrs).to include(indicators: nil)
    end
  end
end
