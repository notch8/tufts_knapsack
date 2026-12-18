// Rewrites the pinned "Tufts team status" issue from the Violet board's current sprint, issues and pull requests.
// Run by .github/workflows/team-status.yaml through actions/github-script.

const TITLE = 'Tufts team status';
const GUIDE = 'https://claude.ai/artifact/3tgK1rFygxLegfH6qs6VK7';
const STALE_DAYS = 3;
const NEXT_UP = 3;
const BOARD = 84;
const VIEW = 'https://github.com/orgs/notch8/projects/84/views/15';
const SPRINT_QUERY = 'sprint:@current label:Tufts';
const DAY = 86400000;

// projects: a client whose token can read the organization's project board (GITHUB_TOKEN cannot).
module.exports = async ({ github, projects = github, context }) => {
  const { owner, repo } = context.repo;
  const now = new Date();
  const lookbackDays = now.getUTCDay() === 1 ? 3 : 1;
  const since = new Date(now.getTime() - lookbackDays * DAY);

  const issues = await github.paginate(github.rest.issues.listForRepo, { owner, repo, state: 'all', per_page: 100 });
  const openIssues = issues.filter((i) => !i.pull_request && i.state === 'open' && i.title !== TITLE);
  const pulls = await github.paginate(github.rest.pulls.list, { owner, repo, state: 'all', sort: 'updated', direction: 'desc', per_page: 100 });
  const openPulls = pulls.filter((p) => p.state === 'open');

  const ref = (i) => `#${i.number}`;
  const short = (text, max = 60) => (text.length > max ? `${text.slice(0, max - 1).trimEnd()}…` : text);
  const item = (i) => `${ref(i)} ${short(i.title)}`;
  const owners = (i) => i.assignees.map((a) => a.login);
  const hasLabel = (i, name) => i.labels.some((l) => l.name === name);
  const daysAgo = (time) => Math.floor((now.getTime() - new Date(time).getTime()) / DAY);
  const days = (n) => `${n} day${n === 1 ? '' : 's'}`;
  const day = (iso) => new Date(iso).toLocaleDateString('en-US', { timeZone: 'America/Los_Angeles', month: 'short', day: 'numeric' });
  // Sprint dates are calendar days stored as midnight UTC.
  const dateOnly = (iso) => new Date(iso).toLocaleDateString('en-US', { timeZone: 'UTC', month: 'short', day: 'numeric' });
  const plain = (text) => text.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/@(\w)/g, '$1').replace(/\s+/g, ' ').trim();

  // "Closes #N", "Fixes #N" or "Refs #N" in a PR body links it; a bare "#N" mentioned for context does not.
  const linked = new Map();
  const issueRef = new RegExp(`\\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|refs?)\\b:?\\s+(?:${owner}/${repo})?#(\\d+)\\b`, 'gi');
  for (const p of pulls) {
    const numbers = new Set([...(p.body || '').matchAll(issueRef)].map((m) => Number(m[1])));
    for (const n of numbers) linked.set(n, [...(linked.get(n) || []), p]);
  }

  const approvals = new Map();
  for (const p of openPulls.filter((pr) => !pr.draft)) {
    const reviews = await github.paginate(github.rest.pulls.listReviews, { owner, repo, pull_number: p.number, per_page: 100 });
    approvals.set(p.number, [...new Set(reviews.filter((r) => r.state === 'APPROVED').map((r) => r.user.login))]);
  }

  // This week's work is the Violet board's "Current TUFTS" view, in board order: planning moves tickets in and out of the sprint whatever their milestone.
  const { organization } = await projects.graphql(`query($filter: String!) {
    organization(login: "${owner}") { projectV2(number: ${BOARD}) {
      sprint: field(name: "Sprint") { ... on ProjectV2IterationField { configuration { iterations { title startDate duration } } } }
      items(first: 100, query: $filter) { nodes {
        status: fieldValueByName(name: "Status") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
        content { ... on Issue { number title url state updatedAt repository { nameWithOwner } assignees(first: 10) { nodes { login } } labels(first: 30) { nodes { name } } } }
      } }
    } } }`, { filter: SPRINT_QUERY });
  const board = organization.projectV2;
  const sprint = board.sprint.configuration.iterations[0];
  const sprintEnd = new Date(new Date(sprint.startDate).getTime() + (sprint.duration - 1) * DAY);
  const tickets = board.items.nodes
    .filter((n) => n.content && n.content.number && n.status)
    .map((n) => ({
      ...n.content,
      status: n.status.name,
      local: n.content.repository.nameWithOwner === `${owner}/${repo}`,
      assignees: n.content.assignees.nodes,
      labels: n.content.labels.nodes,
    }))
    .filter((t) => !['Epics', 'Deploy to Production', 'Done'].includes(t.status));
  const doneCount = board.items.nodes.filter((n) => n.status && ['Deploy to Production', 'Done'].includes(n.status.name)).length;
  const tref = (t) => (t.local ? ref(t) : `${t.repository.nameWithOwner}#${t.number}`);
  const titem = (t) => `${tref(t)} ${short(t.title)}`;

  const blockedReason = async (i) => {
    if (!i.local) return 'see the ticket';
    const events = await github.paginate(github.rest.issues.listEvents, { owner, repo, issue_number: i.number, per_page: 100 });
    const labelled = events.filter((e) => e.event === 'labeled' && e.label && e.label.name === 'Blocked').pop();
    const comments = await github.paginate(github.rest.issues.listComments, { owner, repo, issue_number: i.number, per_page: 100 });
    const from = labelled ? new Date(labelled.created_at).getTime() - DAY : 0;
    const why = comments.find((c) => new Date(c.created_at).getTime() >= from) || comments[comments.length - 1];
    return why ? `"${short(plain(why.body), 140)}" (${why.user.login}, ${day(why.created_at)})` : 'no comment says why';
  };

  const lines = [
    `Updated ${now.toLocaleString('en-US', { timeZone: 'America/Los_Angeles', weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })} PT, every weekday, from the [Violet board's Current TUFTS view](${VIEW}). Edits here are overwritten: change the board or comment on the tickets instead. Context and what to pick up when stuck: [Tufts team guide](${GUIDE}).`,
    '',
    `**${sprint.title}**, ${dateOnly(sprint.startDate)} to ${dateOnly(sprintEnd.toISOString())}: ${doneCount} of ${doneCount + tickets.length} Tufts tickets done.`,
    '',
    '**Each day, in this order:** 1. review what waits on you, 2. finish what is in review or QA, 3. keep going on what you are developing, 4. start your next ticket from the top of Ready for Development. Blocked? Comment why on the ticket, add the Blocked label, and take your next one.',
    '',
  ];

  // Work nobody has picked up: a person should claim these first.
  const unclaimed = [
    ...openPulls.filter((p) => !p.draft && !p.requested_reviewers.length && !(approvals.get(p.number) || []).length)
      .map((p) => `- Review ${item(p)} by ${p.user.login}: open ${days(daysAgo(p.created_at))}, no reviewer`),
    ...tickets.filter((t) => !t.assignees.length).map((t) => `- Own ${titem(t)} (${t.status})`),
  ];
  if (unclaimed.length) lines.push('## Nobody has these yet', '', ...unclaimed, '');

  const FINISH = {
    'Code Review': 'in code review',
    'Deploy to Dev': 'merged; deploy to dev',
    'N8 QA': 'check on dev with a screenshot, then close',
  };
  const people = [...new Set([...tickets.flatMap(owners), ...openPulls.flatMap((p) => p.requested_reviewers.map((r) => r.login))])].sort();
  for (const person of people) {
    const section = [];
    const add = (heading, rows) => rows.length && section.push(`**${heading}**`, ...rows, '');

    add('Review', openPulls
      .filter((p) => !p.draft && p.requested_reviewers.some((r) => r.login === person))
      .map((p) => `- ${item(p)} by ${p.user.login}, waiting ${days(daysAgo(p.created_at))}`));

    const finish = [];
    const doing = [];
    const next = [];
    const tufts = [];
    const blocked = [];
    for (const p of openPulls.filter((pr) => pr.user.login === person && (approvals.get(pr.number) || []).length)) {
      finish.push(`- Merge ${item(p)}: approved by ${approvals.get(p.number).join(', ')}`);
    }
    for (const t of tickets.filter((x) => owners(x).includes(person))) {
      const prs = t.local ? linked.get(t.number) || [] : [];
      const open = prs.find((p) => p.state === 'open');
      const quiet = daysAgo(Math.max(new Date(t.updatedAt).getTime(), ...prs.map((p) => new Date(p.updated_at).getTime())));
      const stale = quiet >= STALE_DAYS ? `, quiet ${days(quiet)}` : '';
      const pr = open ? ` ${open.draft ? 'draft' : 'PR'} ${ref(open)}` : '';
      if (hasLabel(t, 'Blocked')) blocked.push(`- ${titem(t)}: ${await blockedReason(t)}`);
      else if (FINISH[t.status]) finish.push(`- ${titem(t)}: ${FINISH[t.status]}${pr}${stale}`);
      else if (t.status === 'In Development') doing.push(`- ${titem(t)}${pr}${stale}`);
      else if (['Client QA', 'Client Verification'].includes(t.status)) tufts.push(`- ${titem(t)} (${t.status})`);
      else next.push(`- ${titem(t)}${t.status === 'Refinement Needed' ? ' (needs refinement)' : ''}`);
    }
    add('Finish', finish);
    add('Developing', doing);
    add('Next up', next.length > NEXT_UP ? [...next.slice(0, NEXT_UP), `- and ${next.length - NEXT_UP} more`] : next);
    add('Blocked', blocked);
    add('With Tufts', tufts);
    if (section.length) lines.push(`## ${person}`, '', ...section);
  }

  const closed = issues.filter((i) => !i.pull_request && i.closed_at && new Date(i.closed_at) >= since);
  const merged = pulls.filter((p) => p.merged_at && new Date(p.merged_at) >= since);
  const done = [...closed.map((i) => `- Closed ${ref(i)} ${i.title}`), ...merged.map((p) => `- Merged ${ref(p)} ${p.title}`)];
  lines.push(`<details><summary>Done since ${day(since.toISOString())} (${done.length})</summary>`, '', done.length ? done.join('\n') : 'Nothing closed or merged.', '', '</details>');

  const body = lines.join('\n');
  const existing = issues.find((i) => !i.pull_request && i.state === 'open' && i.title === TITLE);
  if (existing) {
    await github.rest.issues.update({ owner, repo, issue_number: existing.number, body });
  } else {
    await github.rest.issues.create({ owner, repo, title: TITLE, body, labels: ['Tufts', 'Documentation'] });
  }
};
