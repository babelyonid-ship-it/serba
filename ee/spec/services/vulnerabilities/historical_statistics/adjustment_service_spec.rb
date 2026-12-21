# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::HistoricalStatistics::AdjustmentService, feature_category: :vulnerability_management do
  let_it_be(:project) { create(:project) }

  around do |example|
    travel_to(Date.current) { example.run }
  end

  describe '.execute' do
    let(:project_ids) { [1, 2, 3] }
    let(:mock_service_object) { instance_double(described_class, execute: true) }

    subject(:execute_for_project_ids) { described_class.execute(project_ids) }

    before do
      allow(described_class).to receive(:new).and_return(mock_service_object)
    end

    it 'instantiates the service object for given project ids and calls `execute` on them', :aggregate_failures do
      execute_for_project_ids

      expect(described_class).to have_received(:new).with([1, 2, 3])
      expect(mock_service_object).to have_received(:execute)
    end
  end

  describe '#execute' do
    let(:statistics) { project.vulnerability_historical_statistics.last.reload.as_json(except: [:id, :project_id, :created_at, :updated_at]) }
    let(:project_ids) { [project.id] }

    let(:expected_statistics) do
      {
        'total' => 2,
        'critical' => 1,
        'high' => 1,
        'medium' => 0,
        'low' => 0,
        'info' => 0,
        'unknown' => 0,
        'letter_grade' => 'f',
        'date' => Date.current.to_s,
        "security_project_tracked_context_id" => nil
      }
    end

    subject(:adjust_statistics) { described_class.new(project_ids).execute }

    context 'when more than 1000 projects is provided' do
      let(:project_ids) { (1..1001).to_a }

      it 'raises error' do
        expect { adjust_statistics }.to raise_error do |error|
          expect(error.class).to eql(described_class::TooManyProjectsError)
          expect(error.message).to eql('Cannot adjust statistics for more than 1000 projects')
        end
      end
    end

    context 'when there is no vulnerability_statistic record for project' do
      it 'does not create a new record in database' do
        expect { adjust_statistics }.not_to change { Vulnerabilities::Statistic.count }
      end
    end

    context 'when there is vulnerability_statistic record for project' do
      let_it_be(:vulnerability_statistic) { create(:vulnerability_statistic, project: project, total: 2, critical: 1, high: 1) }

      context 'when there is no vulnerability_historical_statistic record for project' do
        it 'creates a new record' do
          expect { adjust_statistics }.to change { Vulnerabilities::HistoricalStatistic.count }.by(1)
        end

        it 'sets the correct values for the record' do
          adjust_statistics

          expect(statistics).to eq(expected_statistics)
        end

        it 'returns the correct values' do
          expect(adjust_statistics).to eq([project.id])
        end
      end

      context 'when there is already a vulnerability_historical_statistic record for project' do
        let_it_be(:vulnerability_historical_statistic) { create(:vulnerability_historical_statistic, project: project) }

        it 'does not create a new record in database' do
          expect { adjust_statistics }.not_to change { Vulnerabilities::Statistic.count }
        end

        it 'sets the correct values for the record' do
          adjust_statistics

          expect(statistics).to eq(expected_statistics)
        end

        it 'returns the correct values' do
          expect(adjust_statistics).to eq([])
        end
      end
    end
  end

  describe 'security_project_tracked_context_id' do
    let_it_be(:tracked_context) { create(:security_project_tracked_context, :default, project: project) }
    let_it_be(:other_tracked_context) { create(:security_project_tracked_context, :tracked, project: project, context_name: 'release-1.0') }

    let(:project_ids) { [project.id] }
    let(:historical_statistic) { Vulnerabilities::HistoricalStatistic.find_by(project: project, date: Date.current) }

    subject(:adjust_statistics) { described_class.new(project_ids).execute }

    context 'when the vulnerability_statistic record has a tracked context' do
      before do
        create(:vulnerability_statistic, project: project, total: 1, critical: 1,
          security_project_tracked_context_id: tracked_context.id)
      end

      context 'when there is no vulnerability_historical_statistic record for today' do
        it 'copies the tracked context to the new record' do
          adjust_statistics

          expect(historical_statistic.security_project_tracked_context_id).to eq(tracked_context.id)
        end
      end

      context 'when the vulnerability_historical_statistic record for today has no tracked context' do
        before do
          create(:vulnerability_historical_statistic, project: project, date: Date.current,
            security_project_tracked_context_id: nil)
        end

        it 'sets the tracked context on the existing record', :aggregate_failures do
          expect { adjust_statistics }.not_to change { Vulnerabilities::HistoricalStatistic.count }
          expect(historical_statistic.security_project_tracked_context_id).to eq(tracked_context.id)
        end
      end

      context 'when the vulnerability_historical_statistic record for today has a different tracked context' do
        before do
          create(:vulnerability_historical_statistic, project: project, date: Date.current,
            security_project_tracked_context_id: other_tracked_context.id)
        end

        it 'replaces the tracked context on the existing record', :aggregate_failures do
          expect { adjust_statistics }.not_to change { Vulnerabilities::HistoricalStatistic.count }
          expect(historical_statistic.security_project_tracked_context_id).to eq(tracked_context.id)
        end
      end
    end

    context 'when the vulnerability_statistic record has no tracked context' do
      before do
        create(:vulnerability_statistic, project: project, total: 1, critical: 1,
          security_project_tracked_context_id: nil)
      end

      it 'leaves the tracked context of the new record empty' do
        adjust_statistics

        expect(historical_statistic.security_project_tracked_context_id).to be_nil
      end

      context 'when the vulnerability_historical_statistic record for today already has a tracked context' do
        before do
          create(:vulnerability_historical_statistic, project: project, date: Date.current,
            security_project_tracked_context_id: tracked_context.id)
        end

        it 'keeps the existing tracked context' do
          adjust_statistics

          expect(historical_statistic.security_project_tracked_context_id).to eq(tracked_context.id)
        end
      end
    end

    context 'with multiple projects' do
      let_it_be(:other_project) { create(:project) }
      let_it_be(:other_project_context) { create(:security_project_tracked_context, :default, project: other_project) }

      let(:project_ids) { [project.id, other_project.id] }

      before do
        create(:vulnerability_statistic, project: project, security_project_tracked_context_id: tracked_context.id)
        create(:vulnerability_statistic, project: other_project,
          security_project_tracked_context_id: other_project_context.id)
      end

      it 'sets the tracked context of each project in a single query', :aggregate_failures do
        expect { adjust_statistics }.not_to exceed_query_limit(1)

        expect(Vulnerabilities::HistoricalStatistic.by_projects(project_ids)
          .pluck(:project_id, :security_project_tracked_context_id))
          .to contain_exactly([project.id, tracked_context.id], [other_project.id, other_project_context.id])
      end
    end
  end

  describe 'filter_inserted_project_ids' do
    let_it_be(:project_2) { create(:project) }
    let_it_be(:vulnerability_statistic_1) { create(:vulnerability_statistic, project: project, total: 2, critical: 1, high: 1) }
    let_it_be(:vulnerability_statistic_2) { create(:vulnerability_statistic, project: project_2, total: 2, critical: 1, high: 1) }
    let(:project_ids) { [project.id, project_2.id] }

    subject(:adjust_statistics) { described_class.new(project_ids).execute }

    context 'when new records are created' do
      it 'returns the correct values' do
        expect(adjust_statistics).to match_array(project_ids)
      end
    end

    context 'when records are being updated' do
      let!(:vulnerability_historical_statistic) { create(:vulnerability_historical_statistic, project: project_2, total: 2, critical: 1, high: 1) }

      it 'returns the correct values' do
        expect(adjust_statistics).to match_array([project.id]) # the project that inserted a record
      end
    end
  end
end
