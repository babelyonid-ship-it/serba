# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::ProjectIdsWithRecords, feature_category: :vulnerability_management do
  describe '.for_project_ids' do
    let_it_be(:project_with_setting) do
      create(:project).tap { |project| project.project_setting.update!(has_vulnerabilities: true) }
    end

    let_it_be(:project_with_reads) do
      create(:project).tap do |project|
        create(:vulnerability_read, project: project)
        project.project_setting.update!(has_vulnerabilities: false)
      end
    end

    let_it_be(:project_with_statistic) do
      create(:project).tap do |project|
        create(:vulnerability_statistic, project: project)
        project.project_setting.update!(has_vulnerabilities: false)
      end
    end

    let_it_be(:project_with_reads_and_no_settings_row) do
      create(:project).tap do |project|
        create(:vulnerability_read, project: project)
        project.project_setting.delete
      end
    end

    let_it_be(:project_without_records) { create(:project) }

    let(:project_ids) do
      [project_with_setting, project_with_reads, project_with_statistic, project_with_reads_and_no_settings_row,
        project_without_records].map(&:id)
    end

    subject(:result) { described_class.for_project_ids(project_ids) }

    it 'returns the projects with the setting or reads as reads ids' do
      expect(result.reads_ids).to contain_exactly(
        project_with_setting.id, project_with_reads.id, project_with_reads_and_no_settings_row.id
      )
    end

    it 'returns the projects with the setting or a statistics row as statistics ids' do
      expect(result.statistics_ids).to contain_exactly(project_with_setting.id, project_with_statistic.id)
    end

    context 'when the setting is off for a project that has reads and a statistics row' do
      let_it_be(:project_with_both) do
        create(:project).tap do |project|
          create(:vulnerability_read, project: project)
          create(:vulnerability_statistic, project: project)
          project.project_setting.update!(has_vulnerabilities: false)
        end
      end

      let(:project_ids) { [project_with_both.id] }

      it 'returns the project in both sets', :aggregate_failures do
        expect(result.reads_ids).to contain_exactly(project_with_both.id)
        expect(result.statistics_ids).to contain_exactly(project_with_both.id)
      end
    end

    context 'when every project has the setting' do
      let(:project_ids) { [project_with_setting.id] }

      it 'returns the projects without looking up their reads or statistics rows', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { result }

        expect(recorder.log).not_to include(a_string_matching(/vulnerability_reads|vulnerability_statistics/))
        expect(result).to have_attributes(
          reads_ids: contain_exactly(project_with_setting.id),
          statistics_ids: contain_exactly(project_with_setting.id)
        )
      end
    end

    context 'when no project ids are given' do
      let(:project_ids) { [] }

      it 'returns empty sets without querying', :aggregate_failures do
        expect { result }.not_to exceed_query_limit(0)
        expect(result).to have_attributes(reads_ids: be_empty, statistics_ids: be_empty)
      end
    end
  end
end
