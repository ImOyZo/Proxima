/// The initial-assessment question bank, bundled with the app.
///
/// Grading happens on the device, so the answer key ships inside the app. That
/// is fine for a self-assessment, but a user who decompiles the app can read
/// it and could also write any score to their own Firestore data. Only a
/// server (e.g. Cloud Functions) could grade in a way the user can't tamper
/// with.
library;

class AssessmentQuestion {
  const AssessmentQuestion({
    required this.id,
    required this.text,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  final String id;
  final String text;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  /// Option ids are letters: a, b, c, ...
  static String optionId(int index) => String.fromCharCode(97 + index);

  String get correctOptionId => optionId(correctIndex);
}

class AssessmentCategory {
  const AssessmentCategory({
    required this.slug,
    required this.name,
    required this.questions,
  });

  final String slug;
  final String name;
  final List<AssessmentQuestion> questions;
}

/// Required level (0-100) per category for each onboarding role. A role's
/// assessment covers exactly these categories.
const Map<String, Map<String, int>> roleRequirements = {
  'Frontend Developer': {
    'programming': 70, 'frontend': 75, 'ui_ux': 55, 'testing': 55, 'security': 50,
  },
  'Backend Developer': {
    'programming': 75, 'backend': 75, 'databases': 70, 'security': 65, 'testing': 55,
  },
  'Data Scientist': {
    'programming': 65, 'data_science': 75, 'databases': 65, 'security': 45,
  },
  'UI/UX Designer': {
    'ui_ux': 75, 'frontend': 55, 'testing': 45,
  },
  'Freelance': {
    'programming': 65, 'frontend': 65, 'backend': 60, 'databases': 55, 'security': 55,
  },
};

/// Used for "Other / Exploring" and unknown roles: every category at 60.
const int defaultRequiredLevel = 60;

/// Requirements for [role], falling back to all categories at
/// [defaultRequiredLevel].
Map<String, int> requirementsFor(String? role) =>
    roleRequirements[role?.trim()] ??
    {for (final c in questionBank) c.slug: defaultRequiredLevel};

AssessmentCategory? categoryBySlug(String slug) {
  for (final c in questionBank) {
    if (c.slug == slug) return c;
  }
  return null;
}

const List<AssessmentCategory> questionBank = [
  AssessmentCategory(
    slug: 'programming',
    name: 'Programming Fundamentals',
    questions: [
      AssessmentQuestion(
        id: 'prog-1',
        text: 'Which data structure uses LIFO (Last In, First Out) order?',
        options: ['Queue', 'Stack', 'Linked List', 'Tree'],
        correctIndex: 1,
        explanation: 'A stack removes the most recently added item first. A queue is FIFO.',
      ),
      AssessmentQuestion(
        id: 'prog-2',
        text: 'Which HTTP method is idempotent and used to fully replace a resource?',
        options: ['POST', 'PATCH', 'PUT', 'DELETE'],
        correctIndex: 2,
        explanation: 'PUT replaces the whole resource, and repeating it gives the same result. PATCH changes part of it; POST creates.',
      ),
      AssessmentQuestion(
        id: 'prog-3',
        text: 'What is tail recursion?',
        options: [
          'Recursion that never terminates',
          'Recursion where the recursive call is the last operation',
          'A loop disguised as recursion',
          'Recursion with two base cases',
        ],
        correctIndex: 1,
        explanation: 'When the recursive call is the final step, the compiler can reuse the stack frame (tail-call optimization).',
      ),
      AssessmentQuestion(
        id: 'prog-4',
        text: 'What is the time complexity of binary search on a sorted array?',
        options: ['O(1)', 'O(log n)', 'O(n)', 'O(n log n)'],
        correctIndex: 1,
        explanation: 'Each step halves the remaining range, so it takes about log2(n) steps.',
      ),
      AssessmentQuestion(
        id: 'prog-5',
        text: 'What is eventual consistency in distributed systems?',
        options: [
          'All nodes are always in sync',
          'A transaction rollback mechanism',
          'A replication strategy',
          'Data updates propagate to all nodes over time, not instantly',
        ],
        correctIndex: 3,
        explanation: 'Replicas may briefly disagree, but they converge once updates stop.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'frontend',
    name: 'Frontend Development',
    questions: [
      AssessmentQuestion(
        id: 'fe-1',
        text: 'In React, what makes a component re-render?',
        options: [
          'A change to its state or props',
          'Calling console.log inside it',
          'Adding a CSS class in the browser DevTools',
          'Importing it in another file',
        ],
        correctIndex: 0,
        explanation: 'React re-renders a component when its state, props or consumed context change.',
      ),
      AssessmentQuestion(
        id: 'fe-2',
        text: 'Which CSS layout system is designed for one-dimensional layouts (a single row or column)?',
        options: ['Flexbox', 'Grid', 'Floats', 'Tables'],
        correctIndex: 0,
        explanation: 'Flexbox lays items out along one axis; CSS Grid handles rows and columns together.',
      ),
      AssessmentQuestion(
        id: 'fe-3',
        text: 'What does declaring an array with `const` mean in JavaScript?',
        options: [
          "The variable can't be reassigned, but the array's contents can still change",
          "The array can't be changed at all",
          'The array is copied every time it is read',
          'The array is only visible inside loops',
        ],
        correctIndex: 0,
        explanation: '`const` fixes the binding, not the value. Use Object.freeze to make the array itself read-only.',
      ),
      AssessmentQuestion(
        id: 'fe-4',
        text: 'Which element is the most accessible choice for a clickable action?',
        options: ['<button>', '<div onclick="...">', '<span>', '<a> without an href'],
        correctIndex: 0,
        explanation: 'A <button> is focusable, works with the keyboard and is announced correctly by screen readers.',
      ),
      AssessmentQuestion(
        id: 'fe-5',
        text: 'What is the virtual DOM in libraries like React used for?',
        options: [
          'Working out the minimal changes before updating the real DOM',
          'Storing data on the server',
          'Replacing CSS',
          'Running JavaScript on another thread',
        ],
        correctIndex: 0,
        explanation: 'React compares the new virtual tree with the old one and only touches the DOM nodes that changed.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'backend',
    name: 'Backend & APIs',
    questions: [
      AssessmentQuestion(
        id: 'be-1',
        text: 'Which HTTP status code means the client has to authenticate first?',
        options: ['401', '403', '404', '500'],
        correctIndex: 0,
        explanation: '401 Unauthorized means "not authenticated". 403 Forbidden means authenticated but not allowed.',
      ),
      AssessmentQuestion(
        id: 'be-2',
        text: 'What does it mean that a REST API is stateless?',
        options: [
          'Each request carries everything the server needs; no session is kept between requests',
          'The server has no database',
          'Responses never change',
          'Only GET requests are allowed',
        ],
        correctIndex: 0,
        explanation: 'Statelessness lets any server handle any request, which makes scaling simpler.',
      ),
      AssessmentQuestion(
        id: 'be-3',
        text: 'Why move a slow task, like sending emails, to a background job queue?',
        options: [
          'So the API can respond quickly while the task runs separately',
          'To make the email arrive faster',
          'Because queues encrypt the data',
          'To avoid needing a database',
        ],
        correctIndex: 0,
        explanation: 'The request returns right away and a worker processes the job, with retries if it fails.',
      ),
      AssessmentQuestion(
        id: 'be-4',
        text: 'What is horizontal scaling?',
        options: [
          'Adding more servers to share the load',
          "Upgrading one server's CPU and memory",
          'Splitting the code into more files',
          'Increasing the request timeout',
        ],
        correctIndex: 0,
        explanation: 'Horizontal scaling adds machines; vertical scaling makes one machine bigger.',
      ),
      AssessmentQuestion(
        id: 'be-5',
        text: 'What is middleware in a web framework such as Express?',
        options: [
          'A function that runs between receiving a request and sending the response',
          'The database driver',
          'An HTML template',
          'A type of load balancer',
        ],
        correctIndex: 0,
        explanation: 'Middleware handles cross-cutting work such as logging, authentication and parsing request bodies.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'databases',
    name: 'Databases & SQL',
    questions: [
      AssessmentQuestion(
        id: 'db-1',
        text: 'Which SQL clause filters groups after aggregation?',
        options: ['HAVING', 'WHERE', 'ORDER BY', 'LIMIT'],
        correctIndex: 0,
        explanation: 'WHERE filters rows before GROUP BY; HAVING filters the grouped results, e.g. HAVING COUNT(*) > 5.',
      ),
      AssessmentQuestion(
        id: 'db-2',
        text: 'What does an index on a column mainly improve?',
        options: [
          'The speed of lookups and filters on that column',
          'Disk usage',
          'The speed of inserts',
          'Data accuracy',
        ],
        correctIndex: 0,
        explanation: 'Indexes speed up reads but use extra space and make writes slightly slower.',
      ),
      AssessmentQuestion(
        id: 'db-3',
        text: 'Which JOIN returns only the rows that have a match in both tables?',
        options: ['INNER JOIN', 'LEFT JOIN', 'FULL OUTER JOIN', 'CROSS JOIN'],
        correctIndex: 0,
        explanation: 'INNER JOIN keeps matching rows only; LEFT JOIN also keeps unmatched rows from the left table.',
      ),
      AssessmentQuestion(
        id: 'db-4',
        text: 'What does the "A" in ACID stand for?',
        options: ['Atomicity', 'Availability', 'Accuracy', 'Authorization'],
        correctIndex: 0,
        explanation: 'Atomicity: a transaction is applied completely or not at all.',
      ),
      AssessmentQuestion(
        id: 'db-5',
        text: 'What is the main goal of database normalization?',
        options: [
          'Reducing duplicated data and update anomalies',
          'Making every query faster',
          'Encrypting the tables',
          'Keeping all data in one table',
        ],
        correctIndex: 0,
        explanation: 'Each fact is stored once, so it cannot become inconsistent. Joins may get more frequent.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'data_science',
    name: 'Data Analysis & ML',
    questions: [
      AssessmentQuestion(
        id: 'ds-1',
        text: 'Which metric is most useful when classes are very imbalanced, such as 1% fraud?',
        options: ['Precision, recall and F1-score', 'Accuracy', 'Mean squared error', 'R²'],
        correctIndex: 0,
        explanation: 'A model that always says "not fraud" is 99% accurate but useless; recall exposes that.',
      ),
      AssessmentQuestion(
        id: 'ds-2',
        text: 'What is overfitting?',
        options: [
          'The model learns noise in the training data and does poorly on new data',
          'The model is too simple to learn the pattern',
          'The dataset is too large for memory',
          'The model trains too slowly',
        ],
        correctIndex: 0,
        explanation: 'Signs: very high training accuracy with much lower validation accuracy. Too simple is underfitting.',
      ),
      AssessmentQuestion(
        id: 'ds-3',
        text: 'Why split data into training and test sets?',
        options: [
          "To estimate how the model performs on data it hasn't seen",
          'To make training faster',
          'To remove missing values',
          'To increase the amount of data',
        ],
        correctIndex: 0,
        explanation: 'Testing on the training data hides overfitting; the held-out test set gives an honest estimate.',
      ),
      AssessmentQuestion(
        id: 'ds-4',
        text: 'Which chart best shows how a value changes over time?',
        options: ['Line chart', 'Pie chart', 'Histogram', 'Box plot'],
        correctIndex: 0,
        explanation: 'A line chart connects points in time order, making trends easy to see.',
      ),
      AssessmentQuestion(
        id: 'ds-5',
        text: 'What does a correlation coefficient of -0.9 indicate?',
        options: [
          'A strong negative linear relationship',
          'No relationship',
          'A weak positive relationship',
          'That one variable causes the other',
        ],
        correctIndex: 0,
        explanation: 'As one value rises the other falls, almost linearly. Correlation alone does not prove causation.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'ui_ux',
    name: 'UI/UX Design',
    questions: [
      AssessmentQuestion(
        id: 'ux-1',
        text: 'What is the main goal of usability testing?',
        options: [
          'Watching real users try tasks to find where they struggle',
          'Checking that the code has no bugs',
          'Measuring server response times',
          'Choosing the brand colors',
        ],
        correctIndex: 0,
        explanation: 'Even five users trying real tasks usually reveal the biggest usability problems.',
      ),
      AssessmentQuestion(
        id: 'ux-2',
        text: 'Which of these is a low-fidelity prototype?',
        options: [
          'A paper sketch or a simple wireframe',
          'A coded production app',
          'A pixel-perfect mockup with final colors',
          'A marketing video',
        ],
        correctIndex: 0,
        explanation: 'Low-fidelity prototypes are quick and cheap, so ideas can be tested before visual design.',
      ),
      AssessmentQuestion(
        id: 'ux-3',
        text: 'What is the minimum WCAG AA contrast ratio for normal body text?',
        options: ['4.5:1', '2:1', '3:1', '7:1'],
        correctIndex: 0,
        explanation: 'AA needs 4.5:1 for normal text and 3:1 for large text; 7:1 is the stricter AAA level.',
      ),
      AssessmentQuestion(
        id: 'ux-4',
        text: "What does Hick's Law say?",
        options: [
          'The more choices people have, the longer they take to decide',
          'Bigger targets are faster to tap',
          'People read pages in an F-shaped pattern',
          'Users prefer designs that work like ones they already know',
        ],
        correctIndex: 0,
        explanation: "Fewer, well-grouped choices speed up decisions. Bigger targets are Fitts's Law.",
      ),
      AssessmentQuestion(
        id: 'ux-5',
        text: 'What is a user persona?',
        options: [
          'A research-based profile that represents a key group of users',
          'The account of the app administrator',
          "The designer's personal style guide",
          'A list of all registered users',
        ],
        correctIndex: 0,
        explanation: 'Personas summarize real users\' goals and pain points so the team designs for them.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'testing',
    name: 'Software Testing',
    questions: [
      AssessmentQuestion(
        id: 'test-1',
        text: 'What is a flaky test?',
        options: [
          'A test with no assertions',
          'A skipped test',
          'A test that passes and fails intermittently without code changes',
          'A test with too many assertions',
        ],
        correctIndex: 2,
        explanation: 'Flaky tests usually depend on timing, ordering or shared state, and they erode trust in the suite.',
      ),
      AssessmentQuestion(
        id: 'test-2',
        text: 'Which tool is primarily used for API testing?',
        options: ['Selenium', 'Postman', 'Jest', 'Playwright'],
        correctIndex: 1,
        explanation: 'Postman sends and checks HTTP requests. Selenium and Playwright drive browsers; Jest runs JavaScript unit tests.',
      ),
      AssessmentQuestion(
        id: 'test-3',
        text: 'What does "boundary value analysis" mean?',
        options: [
          'Testing only the middle of input ranges',
          'Testing at the edges of input ranges',
          'Skipping boundary checks',
          'Testing only the user interface',
        ],
        correctIndex: 1,
        explanation: 'Bugs cluster at edges: for a range of 1-100, test 0, 1, 100 and 101.',
      ),
      AssessmentQuestion(
        id: 'test-4',
        text: 'Which testing approach checks a module in isolation, with its dependencies mocked?',
        options: ['Integration testing', 'End-to-end testing', 'Unit testing', 'Smoke testing'],
        correctIndex: 2,
        explanation: 'Unit tests isolate one piece of code; integration tests check pieces working together.',
      ),
      AssessmentQuestion(
        id: 'test-5',
        text: 'In the testing pyramid, which layer should have the most tests?',
        options: ['UI', 'Integration', 'Unit', 'Manual'],
        correctIndex: 2,
        explanation: 'Unit tests are fast and cheap, so they form the wide base; slower UI tests sit at the top.',
      ),
    ],
  ),
  AssessmentCategory(
    slug: 'security',
    name: 'Security Fundamentals',
    questions: [
      AssessmentQuestion(
        id: 'sec-1',
        text: 'What is the safest way to store user passwords?',
        options: [
          'Hash them with a slow, salted algorithm such as bcrypt or Argon2',
          'Encrypt them with AES and keep the key in the app',
          'Store them in plain text in a protected database',
          'Hash them with MD5',
        ],
        correctIndex: 0,
        explanation: 'Slow salted hashes make leaked databases expensive to crack. MD5 is fast and broken.',
      ),
      AssessmentQuestion(
        id: 'sec-2',
        text: 'How do you prevent SQL injection?',
        options: [
          'Use parameterized queries (prepared statements)',
          'Hide database error messages',
          'Use POST instead of GET',
          'Limit inputs to 255 characters',
        ],
        correctIndex: 0,
        explanation: 'Parameters are sent separately from the SQL, so user input is never run as code.',
      ),
      AssessmentQuestion(
        id: 'sec-3',
        text: 'Why is it risky to put a secret API key inside a mobile app?',
        options: [
          'Anyone can extract it by decompiling the app',
          'It makes the app slower',
          'App stores reject apps with API keys',
          "It isn't risky if the code is obfuscated",
        ],
        correctIndex: 0,
        explanation: 'Obfuscation only slows attackers down. Secrets belong on a server the user cannot inspect.',
      ),
      AssessmentQuestion(
        id: 'sec-4',
        text: 'What does HTTPS protect against?',
        options: [
          'Eavesdropping on and tampering with data in transit',
          'SQL injection',
          'Weak passwords',
          "Malware on the user's phone",
        ],
        correctIndex: 0,
        explanation: 'TLS encrypts and authenticates the connection; it does not fix bugs on either end.',
      ),
      AssessmentQuestion(
        id: 'sec-5',
        text: 'What is the principle of least privilege?',
        options: [
          'Give each user or component only the access it needs',
          'Give administrators access to everything',
          'Use as few passwords as possible',
          'Let new users read all data until they are verified',
        ],
        correctIndex: 0,
        explanation: 'If an account or component is compromised, the damage is limited to what it could access.',
      ),
    ],
  ),
];

/// Short code shown next to a skill on the profile, e.g. "SEC L2".
const Map<String, String> categoryCodes = {
  'programming': 'PROG',
  'frontend': 'FE',
  'backend': 'BE',
  'databases': 'DB',
  'data_science': 'DS',
  'ui_ux': 'UX',
  'testing': 'TEST',
  'security': 'SEC',
};
