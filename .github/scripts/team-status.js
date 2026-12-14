// Rewrites the pinned "Tufts team status" issue from milestones, issues and pull requests.
// Run by .github/workflows/team-status.yaml through actions/github-script.

const TITLE = 'Tufts team status';
const GUIDE = 'https://claude.ai/artifact/3tgK1rFygxLegfH6qs6VK7';
const STALE_DAYS = 3;
const NEXT_UP = 3;
const DAY = 86400000;

module.exports = async ({ github, context }) => {
  const { owner, repo } = context.repo;
  const now = new Date();
  const lookbackDays = now.getUTCDay() === 1 ? 3 : 1;
  const since = new Date(now.getTime() - lookbackDays * DAY);

  const issues = await github.paginate(github.rest.issues.listForRepo, { owner, repo, state: 'all', per_page: 100 });
  const openIssues = issues.filter((i) => !i.pull_request && i.state === 'open' && i.title !== TITLE);
  const milestones = await github.paginate(github.rest.issues.listMilestones, { owner, repo, state: 'open', sort: 'due_on', per_page: 100 });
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
  // GitHub stores a milestone's due date as midnight UTC on that date; it is due through the end of that day.
  const dueDay = (m) => new Date(m.due_on).toLocaleDateString('en-US', { timeZone: 'UTC', month: 'short', day: 'numeric' });
  const pastDue = (m) => new Date(m.due_on).getTime() + DAY <= now.getTime();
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

  // Overdue milestones, the one due next, and the one after it.
  const overdue = milestones.filter((m) => m.due_on && pastDue(m) && m.open_issues > 0);
  const upcoming = milestones.filter((m) => m.due_on && !pastDue(m)).slice(0, 2);
  const focus = [...overdue, ...upcoming];
  const focusNumbers = new Set(focus.map((m) => m.number));
  // Next up holds only overdue work and the milestone due next; the one after it is a single Later line.
  const nowNumbers = new Set([...overdue, ...upcoming.slice(0, 1)].map((m) => m.number));
  const laterMilestone = upcoming[1];
  const inFocus = openIssues
    .filter((i) => i.milestone && focusNumbers.has(i.milestone.number))
    .sort((a, b) => new Date(a.milestone.due_on) - new Date(b.milestone.due_on));

  const blockedReason = async (i) => {
    const events = await github.paginate(github.rest.issues.listEvents, { owner, repo, issue_number: i.number, per_page: 100 });
    const labelled = events.filter((e) => e.event === 'labeled' && e.label && e.label.name === 'Blocked').pop();
    const comments = await github.paginate(github.rest.issues.listComments, { owner, repo, issue_number: i.number, per_page: 100 });
    const from = labelled ? new Date(labelled.created_at).getTime() - DAY : 0;
    const why = comments.find((c) => new Date(c.created_at).getTime() >= from) || comments[comments.length - 1];
    return why ? `"${short(plain(why.body), 140)}" (${why.user.login}, ${day(why.created_at)})` : 'no comment says why';
  };

  const lines = [
    `Updated ${now.toLocaleString('en-US', { timeZone: 'America/Los_Angeles', weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })} PT, every weekday. Edits here are overwritten; comment on the tickets instead. Context and what to pick up when stuck: [Tufts team guide](${GUIDE}).`,
    '',
    focus.map((m) => {
      const total = m.open_issues + m.closed_issues;
      const left = Math.ceil((new Date(m.due_on).getTime() + DAY - now.getTime()) / DAY);
      const when = pastDue(m) ? `**overdue**, was due ${dueDay(m)}` : `due ${dueDay(m)}, ${days(left)} left`;
      return `**[${m.title}](${m.html_url})** ${when}: ${m.closed_issues} of ${total} closed`;
    }).join('<br>'),
    '',
    '**Each day, in this order:** 1. review what waits on you, 2. finish or merge your own, 3. start your next ticket from the earliest milestone. Blocked? Comment why on the ticket, add the Blocked label, and take your next one.',
    '',
  ];

  // Work nobody has picked up: a person should claim these first.
  const unclaimed = [
    ...openPulls.filter((p) => !p.draft && !p.requested_reviewers.length && !(approvals.get(p.number) || []).length)
      .map((p) => `- Review ${item(p)} by ${p.user.login}: open ${days(daysAgo(p.created_at))}, no reviewer`),
    ...inFocus.filter((i) => !i.assignees.length).map((i) => `- Own ${item(i)} (${i.milestone.title})`),
  ];
  if (unclaimed.length) lines.push('## Nobody has these yet', '', ...unclaimed, '');

  const people = [...new Set([...inFocus.flatMap(owners), ...openPulls.flatMap((p) => p.requested_reviewers.map((r) => r.login))])].sort();
  for (const person of people) {
    const section = [];
    const add = (heading, rows) => rows.length && section.push(`**${heading}**`, ...rows, '');

    add('Review', openPulls
      .filter((p) => !p.draft && p.requested_reviewers.some((r) => r.login === person))
      .map((p) => `- ${item(p)} by ${p.user.login}, waiting ${days(daysAgo(p.created_at))}`));

    const mine = inFocus.filter((i) => owners(i).includes(person));
    const finish = [];
    const blocked = [];
    const next = [];
    const later = [];
    for (const p of openPulls.filter((pr) => pr.user.login === person && (approvals.get(pr.number) || []).length)) {
      finish.push(`- Merge ${item(p)}: approved by ${approvals.get(p.number).join(', ')}`);
    }
    for (const i of mine) {
      const prs = linked.get(i.number) || [];
      const open = prs.find((p) => p.state === 'open');
      const merged = prs.find((p) => p.merged_at);
      const quiet = daysAgo(Math.max(new Date(i.updated_at).getTime(), ...prs.map((p) => new Date(p.updated_at).getTime())));
      const stale = quiet >= STALE_DAYS ? `, quiet ${days(quiet)}` : '';
      if (hasLabel(i, 'Blocked')) blocked.push(`- ${item(i)}: ${await blockedReason(i)}`);
      else if (open) finish.push(`- ${item(i)}: ${open.draft ? 'draft' : 'in review'} ${ref(open)}${stale}`);
      else if (merged) finish.push(`- ${item(i)}: ${ref(merged)} merged; check on dev, then close or say what's left${stale}`);
      else if (nowNumbers.has(i.milestone.number)) next.push(`- ${item(i)} (${i.milestone.title})`);
      else later.push(ref(i));
    }
    add('Finish', finish);
    add('Next up', next.length > NEXT_UP ? [...next.slice(0, NEXT_UP), `- and ${next.length - NEXT_UP} more`] : next);
    add('Blocked', blocked);
    if (later.length) section.push(`Later, in ${laterMilestone.title}: ${later.join(', ')}`, '');
    if (section.length) lines.push(`## ${person}`, '', ...section);
  }

  const laterBlocked = openIssues.filter((i) => hasLabel(i, 'Blocked') && !inFocus.includes(i)).length;
  if (laterBlocked) {
    const query = encodeURIComponent('is:issue is:open label:Blocked');
    lines.push(`${laterBlocked} more blocked tickets in later milestones: [list](https://github.com/${owner}/${repo}/issues?q=${query}).`, '');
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
