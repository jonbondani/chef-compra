<?php
header('Content-Type: application/json');
header('Cache-Control: public, max-age=900');
require __DIR__.'/storage.php';
$cache = $dir.'/prices.json';
if (!is_file($cache) || filemtime($cache) < time()-3600) {
    $context = stream_context_create(['http'=>['timeout'=>8]]);
    $data = @file_get_contents('https://raw.githubusercontent.com/jonbondani/chef-compra/catalog/prices.json',false,$context);
    if ($data && is_array(json_decode($data)) && strlen($data)<2000000) {
        $tmp=tempnam($dir, 'prices-');
        if (file_put_contents($tmp,$data) === strlen($data)) rename($tmp,$cache);
    }
}
if (!is_file($cache)) {http_response_code(503);exit;}
readfile($cache);
