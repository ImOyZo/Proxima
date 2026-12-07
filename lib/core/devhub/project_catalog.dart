/// Built-in DevHub mini-project catalog.
///
/// The original app loaded these from the Wirapath backend. Proxima ships
/// them with the app instead: they are fixed content, so there is nothing to
/// gain from storing them on a server, and it removes a network dependency.
/// Each user's progress on a project lives in Firestore at
/// users/{uid}/mini_projects/{project id}.
///
/// Titles matter: the Profile page maps title keywords to equivalent
/// certifications (see getEquivalentCertForProject in profile_page.dart).
library;

import '../readiness/question_bank.dart' show requirementsFor;

class MiniProjectSpec {
  /// Stable id, also the Firestore document id. Lowercase letters, digits
  /// and hyphens only (the security rules enforce the same pattern).
  final String id;
  final String title;
  final String description;
  final String brief;
  final String level;
  final String duration;
  final String tag;

  /// The readiness category this project trains (a question_bank slug), or
  /// '' when it doesn't map to one.
  final String category;

  /// Target roles the project is recommended for.
  final List<String> roles;
  final List<String> relatedSkills;
  final List<String> evaluationCriteria;
  final int sortOrder;

  const MiniProjectSpec({
    required this.id,
    required this.title,
    required this.description,
    required this.brief,
    required this.level,
    required this.duration,
    required this.tag,
    required this.category,
    required this.roles,
    required this.relatedSkills,
    required this.evaluationCriteria,
    required this.sortOrder,
  });

  /// The keys MiniProject.fromMap reads.
  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'brief': brief,
        'level': level,
        'duration': duration,
        'tag': tag,
        'category': category,
        'related_skills': relatedSkills,
        'evaluation_criteria': evaluationCriteria,
        'sort_order': sortOrder,
        'is_active': true,
      };
}

const _fe = 'Frontend Developer';
const _be = 'Backend Developer';
const _ds = 'Data Scientist';
const _ux = 'UI/UX Designer';
const _fl = 'Freelance';

/// Every brief ends with this, so the AI reviewer has something to read
/// even when the work itself is mostly images or binaries.
const _readmeNote =
    ' Include a README.md that explains how to run or view your work and the '
    'main decisions you made.';

const List<MiniProjectSpec> miniProjectCatalog = [
  // ── Frontend ────────────────────────────────────────────────────────────
  MiniProjectSpec(
    id: 'portfolio-landing-page',
    title: 'Portfolio Landing Page',
    description: 'Build a responsive one-page portfolio with semantic HTML and modern CSS.',
    brief: 'Create a personal portfolio landing page with a hero section, an '
        'about section, a project grid and a contact form. Use semantic HTML5 '
        'elements, a mobile-first layout and no CSS framework.$_readmeNote',
    level: 'Beginner',
    duration: '3 hrs',
    tag: 'HTML & CSS',
    category: 'frontend',
    roles: [_fe, _fl],
    relatedSkills: ['HTML5', 'CSS', 'Responsive Design', 'Accessibility'],
    evaluationCriteria: [
      'Uses semantic HTML elements (header, main, section, footer)',
      'Layout adapts cleanly from mobile to desktop widths',
      'Contact form has labels and basic validation',
      'Images have alt text and colours have readable contrast',
    ],
    sortOrder: 10,
  ),
  MiniProjectSpec(
    id: 'css-responsive-mastery',
    title: 'CSS Responsive Mastery',
    description: 'Build an accessible, responsive UI page with CSS Grid, Flexbox and media queries.',
    brief: 'Recreate a product listing page with a filter sidebar, a card '
        'grid and a sticky header. Use CSS Grid for the page layout, Flexbox '
        'for components, and media queries or container queries for three '
        'breakpoints. Meet WCAG 2.1 AA for contrast and keyboard focus.'
        '$_readmeNote',
    level: 'Intermediate',
    duration: '4 hrs',
    tag: 'CSS',
    category: 'frontend',
    roles: [_fe, _ux],
    relatedSkills: ['CSS Grid', 'Flexbox', 'Media Queries', 'WCAG 2.1'],
    evaluationCriteria: [
      'Uses CSS Grid for page layout and Flexbox for components',
      'Works at mobile, tablet and desktop breakpoints',
      'Visible keyboard focus styles and sufficient colour contrast',
      'Styles are organised (variables, no duplicated rules)',
    ],
    sortOrder: 20,
  ),
  MiniProjectSpec(
    id: 'async-javascript-weather',
    title: 'Async JavaScript Weather App',
    description: 'Fetch live weather data with async/await and handle loading and errors.',
    brief: 'Build a small weather app that looks up a city using a public '
        'weather API (for example Open-Meteo, which needs no key). Use '
        'fetch with async/await, show loading and error states, debounce '
        'the search input, and cache the last result in localStorage.'
        '$_readmeNote',
    level: 'Beginner',
    duration: '4 hrs',
    tag: 'JavaScript',
    category: 'programming',
    roles: [_fe, _fl],
    relatedSkills: ['JavaScript', 'Async/Await', 'Fetch API', 'Error Handling'],
    evaluationCriteria: [
      'Uses async/await with try/catch around network calls',
      'Shows clear loading, empty and error states',
      'Search input is debounced',
      'No API keys or secrets committed to the code',
    ],
    sortOrder: 30,
  ),
  MiniProjectSpec(
    id: 'task-tracker-app',
    title: 'Task Tracker App',
    description: 'Build a task tracker with create, edit, filter and persistent state.',
    brief: 'Build a task tracker where users can add, edit, complete and '
        'delete tasks, filter by status, and keep their tasks after a page '
        'reload. Use any component framework you like (React, Vue, Svelte or '
        'Flutter). Keep state management predictable and components small.'
        '$_readmeNote',
    level: 'Beginner',
    duration: '5 hrs',
    tag: 'State',
    category: 'frontend',
    roles: [_fe, _fl],
    relatedSkills: ['Components', 'State Management', 'Local Storage'],
    evaluationCriteria: [
      'Supports add, edit, complete and delete',
      'Filtering by status works',
      'Tasks persist after a reload',
      'State changes flow through one clear place (store, reducer or provider)',
    ],
    sortOrder: 40,
  ),
  MiniProjectSpec(
    id: 'react-component-library',
    title: 'React Component Library',
    description: 'Design reusable, documented UI components with props and variants.',
    brief: 'Build five reusable React components (Button, Input, Modal, '
        'Tabs, Toast) with variants, sizes and disabled states. Type the '
        'props with TypeScript, make each component keyboard-accessible, '
        'and document them with Storybook or a demo page.$_readmeNote',
    level: 'Intermediate',
    duration: '8 hrs',
    tag: 'React',
    category: 'frontend',
    roles: [_fe],
    relatedSkills: ['React', 'TypeScript', 'Accessibility', 'Storybook'],
    evaluationCriteria: [
      'Components are reusable through props, not copy-paste',
      'Props are typed and have sensible defaults',
      'Modal and Tabs are keyboard-accessible (focus trap, arrow keys)',
      'Each component is documented with usage examples',
    ],
    sortOrder: 50,
  ),
  MiniProjectSpec(
    id: 'react-testing-fundamentals',
    title: 'React Testing Fundamentals',
    description: 'Build a checkout form using TDD with Jest and React Testing Library.',
    brief: 'Build a checkout form (shipping address, payment method, order '
        'summary) test-first. Write unit tests for validation logic and '
        'component tests with React Testing Library that query by role and '
        'label, cover the error paths, and mock the network call that '
        'places the order.$_readmeNote',
    level: 'Intermediate',
    duration: '6 hrs',
    tag: 'Testing',
    category: 'testing',
    roles: [_fe],
    relatedSkills: ['Jest', 'React Testing Library', 'TDD', 'Mocking'],
    evaluationCriteria: [
      'Validation logic has unit tests',
      'Component tests query by role or label, not implementation details',
      'Error and edge cases are tested, not only the happy path',
      'Network calls are mocked so tests run offline',
    ],
    sortOrder: 60,
  ),
  MiniProjectSpec(
    id: 'analytics-chart-dashboard',
    title: 'Analytics Chart Dashboard',
    description: 'Turn a CSV dataset into an interactive dashboard with charts and filters.',
    brief: 'Pick a public CSV dataset and build a dashboard with at least '
        'three chart types, a date or category filter and summary KPI '
        'cards. Charts need titles, labelled axes and readable colours.'
        '$_readmeNote',
    level: 'Intermediate',
    duration: '6 hrs',
    tag: 'Data Viz',
    category: 'data_science',
    roles: [_fe, _ds],
    relatedSkills: ['Data Visualisation', 'Chart Libraries', 'Data Cleaning'],
    evaluationCriteria: [
      'At least three appropriate chart types',
      'Filters update every chart consistently',
      'Charts have titles, axis labels and legends where needed',
      'Data loading and cleaning steps are explained',
    ],
    sortOrder: 70,
  ),

  // ── Backend ─────────────────────────────────────────────────────────────
  MiniProjectSpec(
    id: 'bookstore-rest-api',
    title: 'Bookstore REST API',
    description: 'Design a CRUD REST API with validation, pagination and proper status codes.',
    brief: 'Build a REST API for a bookstore with books, authors and '
        'reviews. Support CRUD, pagination and filtering, validate every '
        'request body, return correct HTTP status codes, and document the '
        'endpoints with OpenAPI or a Postman collection.$_readmeNote',
    level: 'Beginner',
    duration: '6 hrs',
    tag: 'REST',
    category: 'backend',
    roles: [_be, _fl],
    relatedSkills: ['REST', 'HTTP', 'Validation', 'OpenAPI'],
    evaluationCriteria: [
      'Resource-oriented routes with correct HTTP methods',
      'Request bodies are validated and errors return 4xx with a message',
      'List endpoints support pagination',
      'Endpoints are documented (OpenAPI, Postman or README)',
    ],
    sortOrder: 110,
  ),
  MiniProjectSpec(
    id: 'inventory-sql-database',
    title: 'Inventory SQL Database',
    description: 'Model an inventory system in SQL with constraints, indexes and reports.',
    brief: 'Design a relational schema for a small shop inventory: products, '
        'suppliers, stock movements and orders. Normalise to third normal '
        'form, add foreign keys, constraints and indexes, seed sample data, '
        'and write five reporting queries (for example low stock and best '
        'sellers).$_readmeNote',
    level: 'Intermediate',
    duration: '5 hrs',
    tag: 'SQL',
    category: 'databases',
    roles: [_be, _ds],
    relatedSkills: ['SQL', 'Normalisation', 'Indexes', 'Constraints'],
    evaluationCriteria: [
      'Schema is normalised with primary and foreign keys',
      'Constraints prevent invalid data (NOT NULL, CHECK, UNIQUE)',
      'Indexes support the reporting queries',
      'Five working reporting queries with sample output',
    ],
    sortOrder: 120,
  ),
  MiniProjectSpec(
    id: 'jwt-auth-service',
    title: 'JWT Auth Service',
    description: 'Build secure sign-up and login with hashed passwords and JWT access tokens.',
    brief: 'Build an authentication service with sign-up, login, logout and '
        'a protected route. Hash passwords with bcrypt or argon2, issue '
        'short-lived JWT access tokens with refresh tokens, rate-limit '
        'login attempts, and keep secrets in environment variables.'
        '$_readmeNote',
    level: 'Intermediate',
    duration: '6 hrs',
    tag: 'Security',
    category: 'security',
    roles: [_be],
    relatedSkills: ['JWT', 'Password Hashing', 'Rate Limiting', 'OWASP'],
    evaluationCriteria: [
      'Passwords are hashed with bcrypt or argon2, never stored in plain text',
      'Access tokens expire and can be refreshed',
      'Login is rate-limited against brute force',
      'Secrets come from environment variables, not the code',
    ],
    sortOrder: 130,
  ),
  MiniProjectSpec(
    id: 'websocket-chat-server',
    title: 'WebSocket Chat Server',
    description: 'Build a real-time chat server with rooms, presence and message history.',
    brief: 'Build a WebSocket chat server with rooms, join and leave events, '
        'online presence and the last 50 messages of history per room. '
        'Validate and size-limit incoming messages, and handle disconnects '
        'cleanly. Include a minimal client to demo it.$_readmeNote',
    level: 'Advanced',
    duration: '8 hrs',
    tag: 'Real-time',
    category: 'backend',
    roles: [_be],
    relatedSkills: ['WebSockets', 'Concurrency', 'Event-driven Design'],
    evaluationCriteria: [
      'Supports multiple rooms with join and leave events',
      'New joiners receive recent message history',
      'Incoming messages are validated and size-limited',
      'Disconnects are handled without leaking resources',
    ],
    sortOrder: 140,
  ),

  // ── Data science ────────────────────────────────────────────────────────
  MiniProjectSpec(
    id: 'house-price-regression',
    title: 'House Price Regression',
    description: 'Predict house prices with feature engineering and regression models.',
    brief: 'Using a public housing dataset, explore the data, engineer '
        'features, and compare a linear baseline with at least one tree-based '
        'model. Use a proper train/test split or cross-validation, report '
        'MAE and RMSE, and explain which features matter most.$_readmeNote',
    level: 'Beginner',
    duration: '6 hrs',
    tag: 'Regression',
    category: 'data_science',
    roles: [_ds],
    relatedSkills: ['Python', 'pandas', 'scikit-learn', 'Feature Engineering'],
    evaluationCriteria: [
      'Exploratory analysis with cleaning of missing values and outliers',
      'Train/test split or cross-validation without data leakage',
      'Compares a baseline with a stronger model using MAE/RMSE',
      'Explains feature importance and model limitations',
    ],
    sortOrder: 210,
  ),
  MiniProjectSpec(
    id: 'customer-churn-classification',
    title: 'Customer Churn Classification',
    description: 'Predict customer churn on an imbalanced dataset and explain the results.',
    brief: 'Build a churn classifier on a telecom or subscription dataset. '
        'Handle class imbalance, tune at least one model, and evaluate with '
        'precision, recall, F1 and ROC-AUC rather than accuracy alone. '
        'Finish with business recommendations based on the model.'
        '$_readmeNote',
    level: 'Intermediate',
    duration: '7 hrs',
    tag: 'Classification',
    category: 'data_science',
    roles: [_ds],
    relatedSkills: ['Classification', 'Imbalanced Data', 'Model Evaluation'],
    evaluationCriteria: [
      'Handles class imbalance (resampling or class weights)',
      'Evaluates with precision, recall, F1 and ROC-AUC',
      'Hyperparameters are tuned with validation data',
      'Translates results into business recommendations',
    ],
    sortOrder: 220,
  ),
  MiniProjectSpec(
    id: 'deep-learning-text-classifier',
    title: 'Deep Learning Text Classifier',
    description: 'Train a neural text classifier and compare it with a classical baseline.',
    brief: 'Train a text classifier (for example sentiment or topic) with a '
        'neural model in TensorFlow/Keras or PyTorch, and compare it with a '
        'TF-IDF plus logistic regression baseline. Show training curves, '
        'guard against overfitting, and analyse misclassified examples.'
        '$_readmeNote',
    level: 'Advanced',
    duration: '10 hrs',
    tag: 'Deep Learning',
    category: 'data_science',
    roles: [_ds],
    relatedSkills: ['NLP', 'TensorFlow', 'PyTorch', 'Text Preprocessing'],
    evaluationCriteria: [
      'Text is preprocessed and tokenised consistently',
      'Neural model is compared against a classical baseline',
      'Training curves are shown and overfitting is addressed',
      'Includes an error analysis of misclassified examples',
    ],
    sortOrder: 230,
  ),

  // ── UI/UX ───────────────────────────────────────────────────────────────
  MiniProjectSpec(
    id: 'mobile-wireframe-prototype',
    title: 'Mobile App Wireframe & Prototype',
    description: 'Go from user flow to a clickable prototype for a mobile booking app.',
    brief: 'Design a mobile app for booking a study room. Map the main user '
        'flow, sketch low-fidelity wireframes, then build a clickable '
        'prototype in Figma. Export the screens as PNG or PDF and put the '
        'Figma link, the user flow and your design rationale in the README.',
    level: 'Beginner',
    duration: '5 hrs',
    tag: 'Wireframing',
    category: 'ui_ux',
    roles: [_ux],
    relatedSkills: ['User Flows', 'Wireframing', 'Prototyping', 'Figma'],
    evaluationCriteria: [
      'A documented user flow for the main task',
      'Low-fidelity wireframes before high-fidelity screens',
      'A clickable prototype covering the main flow',
      'Design decisions are explained',
    ],
    sortOrder: 310,
  ),
  MiniProjectSpec(
    id: 'saas-design-system',
    title: 'SaaS Design System',
    description: 'Create a design system with tokens, components and usage guidelines.',
    brief: 'Create a small design system for a SaaS dashboard: colour, type '
        'and spacing tokens, ten core components with states, and usage '
        'guidelines. Export the tokens as JSON or CSS variables and document '
        'the components in Markdown alongside the exported frames.'
        '$_readmeNote',
    level: 'Intermediate',
    duration: '8 hrs',
    tag: 'Design System',
    category: 'ui_ux',
    roles: [_ux, _fe],
    relatedSkills: ['Design Tokens', 'Component Design', 'Documentation'],
    evaluationCriteria: [
      'Defines colour, typography and spacing tokens',
      'Components cover default, hover, focus, disabled and error states',
      'Accessibility guidance for contrast and focus',
      'Usage guidelines with do and don\'t examples',
    ],
    sortOrder: 320,
  ),
  MiniProjectSpec(
    id: 'e-wallet-ui-redesign',
    title: 'E-Wallet UI Redesign',
    description: 'Redesign an e-wallet flow based on a usability review.',
    brief: 'Pick the top-up or transfer flow of an e-wallet app. Run a '
        'heuristic evaluation, list the usability problems, and design a '
        'high-fidelity redesign that fixes them. Document the before and '
        'after with reasons, and test the redesign with at least three '
        'people.$_readmeNote',
    level: 'Advanced',
    duration: '8 hrs',
    tag: 'UX Research',
    category: 'ui_ux',
    roles: [_ux],
    relatedSkills: ['Heuristic Evaluation', 'Usability Testing', 'Hi-fi Design'],
    evaluationCriteria: [
      'Heuristic evaluation identifies concrete usability problems',
      'Redesign addresses each problem found',
      'Usability test with at least three participants is summarised',
      'Before and after comparison with rationale',
    ],
    sortOrder: 330,
  ),

  // ── Freelance ───────────────────────────────────────────────────────────
  MiniProjectSpec(
    id: 'client-proposal-sow',
    title: 'Client Proposal & SOW',
    description: 'Write a project proposal and statement of work for a website client.',
    brief: 'A local café wants a website with online ordering. Write a '
        'proposal and statement of work in Markdown or PDF: scope, '
        'deliverables, milestones, timeline, price with assumptions, and '
        'what is out of scope.$_readmeNote',
    level: 'Beginner',
    duration: '3 hrs',
    tag: 'Freelancing',
    category: '',
    roles: [_fl],
    relatedSkills: ['Scoping', 'Estimation', 'Client Communication'],
    evaluationCriteria: [
      'Clear scope with deliverables and out-of-scope items',
      'Milestones and a realistic timeline',
      'Pricing with stated assumptions',
      'Professional, client-friendly language',
    ],
    sortOrder: 410,
  ),
  MiniProjectSpec(
    id: 'service-contract-sla',
    title: 'Service Contract & SLA',
    description: 'Draft a maintenance contract with a service level agreement.',
    brief: 'Draft a website maintenance contract with an SLA: response and '
        'resolution times by severity, uptime target, support hours, '
        'payment terms, change requests and termination. Explain each '
        'clause in plain language. (A learning exercise, not legal '
        'advice.)$_readmeNote',
    level: 'Intermediate',
    duration: '3 hrs',
    tag: 'Freelancing',
    category: '',
    roles: [_fl],
    relatedSkills: ['Contracts', 'SLA Design', 'Risk Management'],
    evaluationCriteria: [
      'Response and resolution times defined per severity level',
      'Uptime target and how it is measured',
      'Payment, change request and termination terms',
      'Clauses explained in plain language',
    ],
    sortOrder: 420,
  ),
];

final Map<String, MiniProjectSpec> _byId = {
  for (final p in miniProjectCatalog) p.id: p,
};

MiniProjectSpec? miniProjectById(String id) => _byId[id];

/// Projects for [role], most useful first: projects that train the
/// categories with the biggest skill gap come first, then catalog order.
///
/// [gapBySlug] maps a readiness category slug to its gap (required - current).
/// Projects in [alwaysInclude] (e.g. ones the user already started) are kept
/// even when they don't match the role. With no known role, all are listed.
List<MiniProjectSpec> recommendProjects(
  String? role,
  Map<String, num> gapBySlug, {
  Set<String> alwaysInclude = const {},
}) {
  final trimmed = role?.trim() ?? '';
  final knownRole = miniProjectCatalog.any((p) => p.roles.contains(trimmed));
  final requirements = requirementsFor(trimmed);

  bool relevant(MiniProjectSpec p) =>
      !knownRole ||
      p.roles.contains(trimmed) ||
      alwaysInclude.contains(p.id) ||
      // Covers a category the role is assessed on and the user is behind in.
      (requirements.containsKey(p.category) && (gapBySlug[p.category] ?? 0) > 20);

  num gapOf(MiniProjectSpec p) => gapBySlug[p.category] ?? 0;

  final list = miniProjectCatalog.where(relevant).toList()
    ..sort((a, b) {
      final byRole = (b.roles.contains(trimmed) ? 1 : 0) - (a.roles.contains(trimmed) ? 1 : 0);
      if (byRole != 0) return byRole;
      final byGap = gapOf(b).compareTo(gapOf(a));
      if (byGap != 0) return byGap;
      return a.sortOrder.compareTo(b.sortOrder);
    });
  return list;
}
