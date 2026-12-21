# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::FailureReason, feature_category: :dependency_management do
  using RSpec::Parameterized::TableSyntax

  describe '.text_for' do
    let(:texts) do
      {
        resolver: 'The package manager could not resolve the dependencies with this update.',
        registry: 'A private package registry did not respond in time.',
        stale: 'The installed version is no longer affected by the advisory.',
        no_advisory: 'No advisory covers the installed version.',
        policy: 'A fixed version exists, but the upgrade policy does not allow it.',
        requirements: "A fixed version exists, but the project's version requirements do not allow it.",
        no_fix: 'No fixed version is available yet.',
        generic: 'The update could not be completed. The workload job log has the details.'
      }
    end

    where(:reason, :text) do
      'Dependabot::DependencyFileNotResolvable: version solving has failed'                              | :resolver
      'Dependabot::PrivateSourceTimedOut: registry.example.com'                                          | :registry
      'RuntimeError: Dependency not vulnerable!'                                                         | :stale
      'Updater::AdvisoryNotApplicable: no advisory covers 1.2.3'                                         | :no_advisory
      'Updater::SecurityFixExcludedByPolicy: 2.0.0'                                                      | :policy
      'Updater::SecurityFixBlockedByRequirements: 2.0.0'                                                 | :requirements
      'Updater::NoSecurityFixAvailable'                                                                  | :no_fix
      'Dependabot::SomethingNew: details'                                                                | :generic
      ''                                                                                                 | :generic
      'Dependabot::SharedHelpers::HelperSubprocessFailed: failed to select a version for x, x is yanked' | :resolver
      'Dependabot::SharedHelpers::HelperSubprocessFailed: failed to select a version for x'              | :resolver
      'Dependabot::SharedHelpers::HelperSubprocessFailed: no matching version `x` found'                 | :resolver
      'Dependabot::DependencyFileNotResolvable: no matching version `^9` found for package `x`'          | :resolver
      'Dependabot::SharedHelpers::HelperSubprocessFailed: exit 101'                                      | :generic
      'Dependabot::HelperSubprocessFailed: failed to select a version for x'                             | :generic
    end

    with_them do
      it { expect(described_class.text_for(reason)).to eq(texts.fetch(text)) }
    end
  end

  describe '.kept_dependency' do
    where(:stage, :name, :kept) do
      'file_update'  | 'confa' | 'confa'
      'file_update'  | nil     | nil
      'file_update'  | ''      | nil
      'file_update'  | '  '    | nil
      'update_check' | 'confa' | nil
      nil            | 'confa' | nil
    end

    with_them do
      it { expect(described_class.kept_dependency(stage: stage, name: name)).to eq(kept) }
    end
  end
end
