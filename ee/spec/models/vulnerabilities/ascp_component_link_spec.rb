# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::AscpComponentLink, feature_category: :static_application_security_testing do
  describe 'associations' do
    it { is_expected.to belong_to(:vulnerability_finding).class_name('Vulnerabilities::Finding').inverse_of(:ascp_component_link).required }
    it { is_expected.to belong_to(:ascp_component).class_name('Security::Ascp::Component').inverse_of(:vulnerability_finding_ascp_component_links).required }
    it { is_expected.to belong_to(:project).required }
  end

  describe 'validations' do
    subject { build(:vulnerability_finding_ascp_component_link) }

    describe 'uniqueness' do
      before do
        create(:vulnerability_finding_ascp_component_link)
      end

      it { is_expected.to validate_uniqueness_of(:vulnerability_occurrence_id) }
    end
  end

  describe 'scopes' do
    describe '.id_not_before' do
      let_it_be(:links) { create_list(:vulnerability_finding_ascp_component_link, 2) }

      it 'returns the links from the given ID on', :aggregate_failures do
        expect(described_class.id_not_before(links.last.id)).to contain_exactly(links.last)
        expect(described_class.id_not_before(nil)).to match_array(links)
      end
    end

    describe '.with_component_details' do
      let_it_be(:link) { create(:vulnerability_finding_ascp_component_link) }
      let_it_be(:security_context) do
        create(:security_ascp_security_context, :with_guidelines,
          project: link.project, scan: link.ascp_component.scan, component: link.ascp_component)
      end

      it 'preloads the component with its project, security context and guidelines', :aggregate_failures do
        component = described_class.with_component_details.first.ascp_component

        expect(component.association(:project)).to be_loaded
        expect(component.association(:security_context)).to be_loaded
        expect(component.security_context.association(:project)).to be_loaded
        expect(component.security_context.association(:guidelines)).to be_loaded
      end
    end
  end

  describe '.pluck_id_and_vulnerability_id' do
    let_it_be(:finding) { create(:vulnerabilities_finding, :detected) }
    let_it_be(:link) do
      create(:vulnerability_finding_ascp_component_link, project: finding.project, vulnerability_finding: finding)
    end

    let_it_be(:link_without_vulnerability) { create(:vulnerability_finding_ascp_component_link) }

    it 'returns the link ID and vulnerability ID of each link, ordered by link ID', :aggregate_failures do
      expect(described_class.pluck_id_and_vulnerability_id)
        .to eq([[link.id, finding.vulnerability_id], [link_without_vulnerability.id, nil]])

      expect(described_class.pluck_id_and_vulnerability_id(1)).to eq([[link.id, finding.vulnerability_id]])
    end
  end

  describe '.security_contexts_by_finding_id' do
    let_it_be(:link) { create(:vulnerability_finding_ascp_component_link) }
    let_it_be(:link_with_unknown_values) { create(:vulnerability_finding_ascp_component_link) }
    let_it_be(:link_without_context) { create(:vulnerability_finding_ascp_component_link) }

    def create_context(link, **attributes)
      create(:security_ascp_security_context, project: link.project, scan: link.ascp_component.scan,
        component: link.ascp_component, **attributes)
    end

    before_all do
      create_context(link, security_boundary: %w[USER_INPUT ISOLATED], authentication_model: 'false',
        authorization_model: 'standard', data_sensitivity: 'true')
      create_context(link_with_unknown_values, security_boundary: [], authentication_model: 'OAuth2 with JWT',
        authorization_model: 'Role-based access control (RBAC)', data_sensitivity: 'high')
    end

    it 'returns the indexable security context of linked components, keeping only known values' do
      finding_ids = [link, link_with_unknown_values, link_without_context].map(&:vulnerability_occurrence_id) +
        [non_existing_record_id]

      expect(described_class.security_contexts_by_finding_id(finding_ids)).to eq(
        link.vulnerability_occurrence_id => {
          security_boundary: %w[USER_INPUT ISOLATED],
          authentication_model: 'false',
          authorization_model: 'standard',
          data_sensitivity: 'true'
        },
        link_with_unknown_values.vulnerability_occurrence_id => {}
      )
    end

    context 'when known values are stored in a different case' do
      let_it_be(:link_with_mixed_case_values) { create(:vulnerability_finding_ascp_component_link) }

      before_all do
        create_context(link_with_mixed_case_values, security_boundary: [], authentication_model: 'True',
          authorization_model: 'Elevated', data_sensitivity: 'FALSE')
      end

      it 'returns them in lower case, as the vulnerability page displays them' do
        finding_id = link_with_mixed_case_values.vulnerability_occurrence_id

        expect(described_class.security_contexts_by_finding_id([finding_id])).to eq(
          finding_id => { authentication_model: 'true', authorization_model: 'elevated', data_sensitivity: 'false' }
        )
      end
    end

    context 'when the values are missing' do
      let_it_be(:link_with_missing_values) { create(:vulnerability_finding_ascp_component_link) }

      before_all do
        create_context(link_with_missing_values, security_boundary: [], authentication_model: nil,
          authorization_model: nil, data_sensitivity: nil)
      end

      it 'returns an empty context' do
        finding_id = link_with_missing_values.vulnerability_occurrence_id

        expect(described_class.security_contexts_by_finding_id([finding_id])).to eq(finding_id => {})
      end
    end

    context 'when the component has a security context from more than one scan' do
      before do
        later_scan = create(:security_ascp_scan, :incremental, project: link.project)
        create(:security_ascp_security_context, project: link.project, scan: later_scan,
          component: link.ascp_component, security_boundary: %w[PARTNER_BOUNDARY], authentication_model: 'true')
      end

      it 'returns the newest context' do
        expect(described_class.security_contexts_by_finding_id([link.vulnerability_occurrence_id])).to eq(
          link.vulnerability_occurrence_id => { security_boundary: %w[PARTNER_BOUNDARY], authentication_model: 'true' }
        )
      end
    end
  end

  describe 'data consistency constraints' do
    context 'when a link for the same vulnerability already exists' do
      let_it_be(:existing_link) { create(:vulnerability_finding_ascp_component_link) }

      it 'raises the uniqueness violation error' do
        expect do
          duplicate = build(:vulnerability_finding_ascp_component_link,
            vulnerability_finding: existing_link.vulnerability_finding)
          duplicate.save!(validate: false)
        end.to raise_error(ActiveRecord::RecordNotUnique)
      end
    end
  end
end
