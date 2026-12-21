# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'clusters/clusters/cloud_providers/_cloud_provider_selector', feature_category: :deployment_management do
  before do
    render
  end

  it 'renders links to the EKS, AKS, Civo, and GKE cluster creation docs', :aggregate_failures do
    expect(rendered).to have_link(
      s_('ClusterIntegration|Amazon EKS'),
      href: help_page_path('user/infrastructure/clusters/connect/new_eks_cluster.md')
    )
    expect(rendered).to have_link(
      s_('ClusterIntegration|Azure AKS'),
      href: help_page_path('user/infrastructure/clusters/connect/new_aks_cluster.md')
    )
    expect(rendered).to have_link(
      s_('ClusterIntegration|Civo Kubernetes'),
      href: help_page_path('user/infrastructure/clusters/connect/new_civo_cluster.md')
    )
    expect(rendered).to have_link(
      s_('ClusterIntegration|Google GKE'),
      href: help_page_path('user/infrastructure/iac/_index.md')
    )
  end
end
