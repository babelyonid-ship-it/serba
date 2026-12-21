import { groupBy } from 'lodash-es';

const mapSastFinding = (finding) => ({
  line: parseInt(finding.location.startLine, 10),
  description: finding.description,
  details: finding.details,
  severity: finding.severity.toLowerCase(),
  location: finding.location,
  foundByPipelineIid: finding.foundByPipelineIid,
  identifiers: finding.identifiers,
  state: finding.state.toLowerCase(),
  title: finding.title,
});

export const groupSastFindingsByLine = (file, sastData) => {
  const findings = (sastData?.added || [])
    .filter((finding) => finding.location.file === file)
    .map((finding) => mapSastFinding(finding));
  return groupBy(findings, 'line');
};
