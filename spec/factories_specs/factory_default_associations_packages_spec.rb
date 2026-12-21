# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Factory default associations for package records', feature_category: :tooling do
  row = FactoryDefaults::Row

  it_behaves_like 'factory default associations', [
    *%i[
      package_file conan_package_file debian_package_file helm_package_file
      packages_tag package_build_info cargo_metadatum nuget_symbol
      conan_package_reference conan_recipe_revision conan_package_revision
    ].map do |factory|
      row.new(
        factory: factory, skip: :project, passed: { project: :project },
        expected: ->(project, _) { { project: project, package: an_object_having_attributes(project: project) } },
        strategies: %i[create]
      )
    end,
    row.new(
      factory: :helm_file_metadatum, skip: :project, passed: { project: :project },
      expected: ->(project, _) { { project: project, package_file: an_object_having_attributes(project: project) } },
      strategies: %i[create]
    )
  ]

  describe 'traits that replace the default package' do
    let_it_be(:project) { create(:project) }

    it 'builds the :debian_package_file :unknown package in the passed project', :aggregate_failures do
      package_file = nil

      expect { package_file = create(:debian_package_file, :unknown, project: project) }
        .not_to change { Project.count }

      expect(package_file.package.project).to eq(project)
    end

    %i[
      terraform_module nuget snupkg gem unprocessed_gem gemspec gemspec_rz pypi generic generic_zip rpm ml_model cargo
    ].each do |trait|
      it "builds the :package_file :#{trait} package in the passed project", :aggregate_failures do
        package_file = nil

        expect { package_file = create(:package_file, trait, project: project) }.not_to change { Project.count }

        expect(package_file.package.project).to eq(project)
      end
    end
  end
end
