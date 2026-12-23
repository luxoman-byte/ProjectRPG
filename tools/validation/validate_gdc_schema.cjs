// Offline validator for the Game Development Core 1.0 visual-report JSON Schema.
// Uses the AJV already shipped with the running DeepSeek Harness installation; installs nothing.
// Run with the DSH Electron executable and ELECTRON_RUN_AS_NODE=1.
// Only in-memory negative/positive fixtures are checked here; no game or screenshot is produced.

const fs = require('node:fs');
const path = require('node:path');

const schemaPath = path.resolve(
  __dirname,
  '..',
  '..',
  '.dsh',
  'skills',
  'visual-quality-control',
  'references',
  'visual-report-schema.json',
);
const schema = JSON.parse(fs.readFileSync(schemaPath, 'utf8'));
const ajvModule = require(
  require.resolve('ajv/dist/2020', { paths: [process.env.DSH_INSTALL_DIR] }),
);
const Ajv2020 = ajvModule.default || ajvModule;
let failed = 0;

function check(name, condition, details) {
  console.log(`${condition ? 'PASS' : 'FAIL'} ${name}${details ? ` — ${details}` : ''}`);
  if (!condition) failed += 1;
}

let ajv;
try {
  ajv = new Ajv2020({ strict: true, allErrors: true });
  check('AJV_INSTANCE', true);
} catch (error) {
  check('AJV_INSTANCE', false, error.message);
}

if (ajv) {
  let metaValid = false;
  try {
    metaValid = ajv.validateSchema(schema);
  } catch (error) {
    console.log(`META_ERROR ${error.message}`);
  }
  check('DRAFT_2020_12_SCHEMA_COMPILES', Boolean(metaValid), metaValid ? '' : JSON.stringify(ajv.errors));

  let validate;
  try {
    validate = ajv.compile(schema);
    check('AJV_COMPILE', typeof validate === 'function');
  } catch (error) {
    check('AJV_COMPILE', false, error.message);
  }

  if (validate) {
    const keys = [
      'character_quality',
      'proportions',
      'silhouette_readability',
      'environment_quality',
      'texture_treatment',
      'composition',
      'lighting',
      'color_harmony',
      'visual_depth',
      'animation_presentation',
      'interface_consistency',
      'overall_artistic_coherence',
    ];
    const scores = Object.fromEntries(
      keys.map((key) => [key, { score: 8, rationale: 'Fixture only: not an evaluation of a real render.' }]),
    );
    const evidence = {
      id: 'EV-001',
      type: 'screenshot',
      path: 'screenshots/fixture.png',
      description: 'In-memory validation fixture; not a real artifact.',
      inspected_with_read_image: true,
    };
    const defect = {
      id: 'DEF-001',
      severity: 'MAJOR',
      evidence_ids: ['EV-001'],
      location: 'HUD upper-left',
      expected_behavior: 'Readable text per requirement.',
      actual_behavior: 'Fixture text overlaps.',
      supporting_evidence: 'Fixture observation only.',
      proposed_correction: 'Fixture correction.',
      verification_procedure: 'Repeat the same fixture scenario and inspect screenshot.',
      status: 'OPEN',
    };
    const base = {
      status: 'AWAITING_OWNER_APPROVAL',
      scene: {
        id: 'neutral-camera-idle',
        name: 'Neutral camera test',
        gameplay_state: 'idle',
        description: 'Validation fixture; no game render.',
      },
      build_identifier: 'fixture-not-a-build',
      resolution: { width: 1280, height: 720 },
      evidence: [evidence],
      measurements: [
        {
          id: 'M-001',
          name: 'body_h_pct',
          value: 14.5,
          unit: '% H gameplay viewport',
          method: 'Fixture method; excludes cosmetics and HUD.',
          evidence_ids: ['EV-001'],
          classification: 'MEASURED',
          uncertainty: 'Fixture only.',
        },
      ],
      subjective_scores: scores,
      defects: [],
      limitations: ['In-memory schema validation only.'],
      owner_approval_required: true,
    };
    const clone = (value) => JSON.parse(JSON.stringify(value));
    const logEvidence = {
      id: 'EV-LOG',
      type: 'runtime_log',
      path: 'fixture.log',
      description: 'Fixture log.',
      inspected_with_read_image: false,
    };
    const cases = [
      ['valid AWAITING_OWNER_APPROVAL', base, true],
      ['valid ACCEPTED', { ...clone(base), status: 'ACCEPTED', owner_approval_required: false }, true],
      ['valid REJECTED with defect', { ...clone(base), status: 'REJECTED', owner_approval_required: false, defects: [clone(defect)] }, true],
      ['valid UNVERIFIED without screenshot', { ...clone(base), status: 'UNVERIFIED', owner_approval_required: false, evidence: [clone(logEvidence)], limitations: ['No render available.'], measurements: [], defects: [] }, true],
      ['valid BLOCKED', { ...clone(base), status: 'BLOCKED', owner_approval_required: false, evidence: [clone(logEvidence)], limitations: ['Crash prevents visual validation.'], measurements: [], defects: [] }, true],
      ['valid ACCEPTED retains VERIFIED MAJOR history', { ...clone(base), status: 'ACCEPTED', owner_approval_required: false, defects: [{ ...clone(defect), status: 'VERIFIED' }] }, true],
      ['invalid ACCEPTED with owner approval still required', { ...clone(base), status: 'ACCEPTED', owner_approval_required: true }, false],
      ['invalid ACCEPTED without inspected screenshot', { ...clone(base), status: 'ACCEPTED', owner_approval_required: false, evidence: [{ ...clone(evidence), inspected_with_read_image: false }] }, false],
      ['invalid ACCEPTED with OPEN MAJOR', { ...clone(base), status: 'ACCEPTED', owner_approval_required: false, defects: [clone(defect)] }, false],
      ['invalid ACCEPTED with FIXED CRITICAL unverified', { ...clone(base), status: 'ACCEPTED', owner_approval_required: false, defects: [{ ...clone(defect), severity: 'CRITICAL', status: 'FIXED' }] }, false],
      ['invalid AWAITING with owner_approval_required false', { ...clone(base), owner_approval_required: false }, false],
      ['invalid AWAITING without inspected screenshot', { ...clone(base), evidence: [{ ...clone(evidence), inspected_with_read_image: false }] }, false],
      ['invalid REJECTED without defects', { ...clone(base), status: 'REJECTED', owner_approval_required: false }, false],
      ['invalid UNVERIFIED without limitations', { ...clone(base), status: 'UNVERIFIED', owner_approval_required: false, limitations: [] }, false],
      ['invalid BLOCKED without limitations', { ...clone(base), status: 'BLOCKED', owner_approval_required: false, limitations: [] }, false],
      ['invalid missing required field measurements', (() => { const copy = clone(base); delete copy.measurements; return copy; })(), false],
      ['invalid extra top-level property', { ...clone(base), unexpected: 'not allowed' }, false],
      ['invalid unknown severity', { ...clone(base), status: 'REJECTED', owner_approval_required: false, defects: [{ ...clone(defect), severity: 'CATASTROPHIC' }] }, false],
      ['invalid subjective score > 10', (() => { const copy = clone(base); copy.subjective_scores.lighting.score = 11; return copy; })(), false],
      ['invalid missing subjective category', (() => { const copy = clone(base); delete copy.subjective_scores.lighting; return copy; })(), false],
    ];

    for (const [name, data, expected] of cases) {
      let actual = false;
      try {
        actual = Boolean(validate(data));
      } catch {
        actual = false;
      }
      check(name, actual === expected, actual === expected ? '' : JSON.stringify(validate.errors));
    }
  }
}

console.log(failed === 0 ? 'AJV_VALIDATION_AND_NEGATIVE_TESTS_OK' : `AJV_FAILED_${failed}`);
process.exit(failed === 0 ? 0 : 2);
