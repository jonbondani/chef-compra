<?php
declare(strict_types=1);
header('Content-Type: application/json');
header('Cache-Control: no-store');
require __DIR__.'/storage.php';
function failSearch(int $code): never {
    http_response_code($code);
    exit('{}');
}
if ($_SERVER['REQUEST_METHOD'] !== 'POST') failSearch(405);
$input = json_decode(file_get_contents('php://input', false, null, 0, 1025), true);
$name = $input['name'] ?? '';
$unit = $input['unit'] ?? '';
$cp = $input['cp'] ?? '';
if (!is_string($name) || !preg_match("~^[\\p{L}\\p{N}][\\p{L}\\p{N} .,'’%&()+/-]{0,79}$~uD", $name)
    || !is_string($cp) || !preg_match('/^(0[1-9]|[1-4][0-9]|5[0-2])[0-9]{3}$/D', $cp)
    || !in_array($unit, ['kg','l','ud'], true)) failSearch(400);
$body = json_encode(compact('name','unit','cp'));
$key = hash('sha256', $body);
// Tamaño limitado incluso si se consultan muchos productos distintos.
$cache = $dir.'/lookup-'.substr($key,0,3);
$lock = fopen($cache.'.lock','c');
if (!$lock || !flock($lock,LOCK_EX)) failSearch(503);
if (is_file($cache)) {
    $old = json_decode(file_get_contents($cache),true);
    if (($old['key'] ?? '') === $key && $old['until'] > time()) exit(json_encode($old['data']));
}
$limit = fopen($dir.'/search-rate','c+');
if (!$limit || !flock($limit,LOCK_EX)) failSearch(503);
$times = array_filter(json_decode(stream_get_contents($limit),true) ?: [],fn($t)=>$t>time()-60);
if (count($times)>=40) failSearch(429);
$times[]=time();
rewind($limit);
ftruncate($limit,0);
fwrite($limit,json_encode(array_values($times)));
fclose($limit);
putenv('SUPERMERCADOS_TIMEOUT=6');
$cmd = ['/usr/bin/timeout','20',__DIR__.'/env/bin/python','-m','supermercados_mcp.ios','search'];
$process = proc_open($cmd,[['pipe','r'],['pipe','w'],['file','/dev/null','a']],$pipes,__DIR__);
if (!is_resource($process)) failSearch(503);
fwrite($pipes[0],$body);
fclose($pipes[0]);
$data = json_decode(stream_get_contents($pipes[1]),true);
fclose($pipes[1]);
if (proc_close($process)!==0 || !isset($data['prices'],$data['status'])) failSearch(502);
$until = time() + ($data['prices'] ? 1800 : 90);
file_put_contents($cache,json_encode(compact('key','until','data')));
echo json_encode($data);
