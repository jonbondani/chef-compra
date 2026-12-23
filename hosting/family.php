<?php
declare(strict_types=1);
header('Cache-Control: no-store');
header('Content-Type: application/octet-stream');
function finish(int $status): void { http_response_code($status); exit; }
$auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
if (!preg_match('/^Bearer ([a-f0-9]{64})$/D', $auth, $match)) finish(401);
require __DIR__.'/storage.php';
if (!is_dir($dir) || !is_writable($dir)) finish(503);
$db = database($dir);
if ($db) {
    $id = hash('sha256', $match[1]);
    if ($_SERVER['REQUEST_METHOD'] === 'GET') {
        $stmt = $db->prepare('SELECT payload FROM chef_weeks WHERE id=?');
        $stmt->execute([$id]);
        $bytes = $stmt->fetchColumn();
        if ($bytes === false) finish(204);
        echo $bytes;
        exit;
    }
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') finish(405);
    $body = file_get_contents('php://input', false, null, 0, 262145);
    if (!$body || strlen($body)<28 || strlen($body)>262144) finish(413);
    $version = $_SERVER['HTTP_X_REVISION'] ?? '';
    if (!ctype_digit($version)) finish(400);
    if ($version === '0') {
        if ((int)$db->query('SELECT COUNT(*) FROM chef_weeks')->fetchColumn() >= 2000) finish(507);
        $stmt=$db->prepare('INSERT IGNORE INTO chef_weeks (id,revision,payload) VALUES (?,1,?)');
        $stmt->execute([$id,$body]);
    } else {
        $stmt=$db->prepare('UPDATE chef_weeks SET revision=revision+1,payload=? WHERE id=? AND revision=?');
        $stmt->execute([$body,$id,$version]);
    }
    finish($stmt->rowCount() === 1 ? 204 : 409);
}
$path = $dir.'/'.hash('sha256', $match[1]).'.bin';
if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    if (!is_file($path)) finish(204);
    $bytes = file_get_contents($path);
    if ($bytes === false) finish(503);
    echo substr($bytes, 4);
    exit;
}
if ($_SERVER['REQUEST_METHOD'] !== 'POST') finish(405);
$body = file_get_contents('php://input', false, null, 0, 262145);
if (!$body || strlen($body) < 28 || strlen($body) > 262144) finish(413);
$lock = fopen($dir.'/write.lock', 'c');
if (!$lock || !flock($lock, LOCK_EX)) finish(503);
$revision = is_file($path) ? unpack('Nv', file_get_contents($path,false,null,0,4))['v'] : 0;
if (($_SERVER['HTTP_X_REVISION'] ?? '') !== (string)$revision) finish(409);
if (!$revision && count(glob($dir.'/*.bin')) >= 2000) finish(507);
$content = pack('N',$revision+1).$body;
if (file_put_contents($path.'.tmp',$content) !== strlen($content) || !rename($path.'.tmp',$path)) finish(503);
finish(204);
