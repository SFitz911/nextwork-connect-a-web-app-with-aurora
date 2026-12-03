<?php
// Team directory: one form and one table, backed by MySQL (Aurora's writer endpoint on AWS, a MySQL 8 container locally).
// Connection settings come from ../inc/dbinfo.inc, which reads the environment. Writes use PDO prepared statements,
// and every value is escaped when it is printed, not when it is stored, so the database keeps exactly what was typed.
require __DIR__ . '/../inc/dbinfo.inc';

function db(): PDO {
    $dsn = sprintf('mysql:host=%s;dbname=%s;charset=utf8mb4', DB_SERVER, DB_DATABASE);
    $pdo = new PDO($dsn, DB_USERNAME, DB_PASSWORD, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $pdo->exec('CREATE TABLE IF NOT EXISTS people (
        id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        full_name VARCHAR(60) NOT NULL,
        city VARCHAR(60) NOT NULL,
        added_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    )');
    return $pdo;
}

function e(string $s): string { return htmlspecialchars($s, ENT_QUOTES, 'UTF-8'); }

$problem = '';
try {
    $pdo = db();
    if ($_SERVER['REQUEST_METHOD'] === 'POST') {
        $name = trim($_POST['full_name'] ?? '');
        $city = trim($_POST['city'] ?? '');
        if ($name === '' || $city === '' || mb_strlen($name) > 60 || mb_strlen($city) > 60) {
            $problem = 'Both fields are needed, 60 characters at most.';
        } else {
            $pdo->prepare('INSERT INTO people (full_name, city) VALUES (?, ?)')->execute([$name, $city]);
            header('Location: ' . strtok($_SERVER['REQUEST_URI'], '?'), true, 303);   // so a refresh doesn't add the row again
            exit;
        }
    }
    $people = $pdo->query('SELECT id, full_name, city, added_at FROM people ORDER BY id')->fetchAll(PDO::FETCH_ASSOC);
} catch (PDOException $ex) {
    error_log('team directory: ' . $ex->getMessage());   // details go to the server log, never to the page
    $problem = 'The database is not reachable right now.';
    $people = [];
}
?>
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Team directory</title>
  <style>
    body { font: 16px/1.5 system-ui, sans-serif; max-width: 46rem; margin: 2.5rem auto; padding: 0 1rem; }
    form { display: flex; gap: .5rem; margin-bottom: 1.5rem; }
    input { padding: .35rem .5rem; } table { border-collapse: collapse; width: 100%; }
    th, td { text-align: left; padding: .35rem .6rem; border-bottom: 1px solid #ddd; } .problem { color: #b00020; }
  </style>
</head>
<body>
  <h1>Team directory</h1>
  <?php if ($problem): ?><p class="problem"><?= e($problem) ?></p><?php endif; ?>
  <form method="post">
    <input name="full_name" placeholder="Full name" maxlength="60" required>
    <input name="city" placeholder="City" maxlength="60" required>
    <button>Add person</button>
  </form>
  <table>
    <thead><tr><th>#</th><th>Name</th><th>City</th><th>Added</th></tr></thead>
    <tbody>
    <?php foreach ($people as $p): ?>
      <tr data-id="<?= (int)$p['id'] ?>"><td><?= (int)$p['id'] ?></td><td><?= e($p['full_name']) ?></td><td><?= e($p['city']) ?></td><td><?= e($p['added_at']) ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table>
  <p><?= count($people) ?> people.</p>
</body>
</html>
