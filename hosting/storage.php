<?php
// La configuración privada se instala fuera del directorio web.
$dir = getenv('CHEF_DATA') ?: dirname(__DIR__).'/chef-private';
if (!is_dir($dir) || !is_writable($dir)) {http_response_code(503);exit;}
function database(string $dir): ?PDO {
    if (!is_file($dir.'/database.php')) return null;
    $pdo = require $dir.'/database.php';
    if (!$pdo instanceof PDO) {http_response_code(503); exit;}
    return $pdo;
}
