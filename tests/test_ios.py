import unittest
from unittest.mock import patch

from supermercados_mcp.ios import quotes


class Prices(unittest.TestCase):
    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_comparables(self, search):
        search.return_value = {
            "dia": {"productos": [
                {"nombre": "Tomate frito", "precio_por_unidad": "0.80 €/kg"},
                {"nombre": "Tomate", "precio_por_unidad": "0.90 €/l"},
                {"nombre": "Tomate pera", "precio_por_unidad": "1.20 €/kg"},
                {"nombre": "Tomate rosa", "precio_por_unidad": "1.10 €/kg", "disponible": False},
                {"nombre": "Tomate rama", "ean":"12345678", "precio_por_unidad": "1.15 €/kg"},
            ]},
            "aldi": {"error": "Sin conexión"},
        }
        self.assertEqual(quotes("tomate", "kg"), [
            {"store": "Dia", "cents": 115, "source": "Tomate rama", "ean":"12345678"}
        ])

    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_fuera_de_catalogo(self, search):
        from supermercados_mcp.ios import search as live
        stores = ["mercadona", "carrefour", "dia", "lidl", "aldi"]
        search.return_value = {key: {"productos": []} for key in stores}
        search.return_value["carrefour"] = {"error": "Sin respuesta"}
        search.return_value["dia"] = {"productos": [
            {"nombre": "Galletas de avena", "precio_por_unidad": "1.00 €/kg"},
            {"nombre": "Copos de avena 500 g", "precio_por_unidad": "1.64 €/kg"},
        ]}
        result = live("Avena", "kg", "28001")
        search.assert_called_once_with("Avena", stores, "28001", 50, generales=("carrefour",))
        self.assertEqual(len(result["status"]), 5)
        self.assertEqual(result["status"]["Carrefour"], "error")
        self.assertEqual(result["status"]["Dia"], "ok")
        self.assertEqual(result["prices"][0]["cents"], 164)
        self.assertEqual(result["prices"][0]["pack"], .5)
        self.assertEqual(live("Avena", "l", "28001")["prices"], [])

    def test_multi_pack(self):
        from supermercados_mcp.ios import size
        self.assertEqual(size("Café molido 2 x 250 g", "kg"), .5)

    def test_precios_por_formato(self):
        from supermercados_mcp.ios import comparable
        self.assertEqual(comparable({"precio":1.75,"formato":"250 g"}, "kg"), (700,.25))
        self.assertEqual(comparable({"precio":2.79,"formato":"2x80 g"}, "kg"), (1744,.16))
        self.assertEqual(comparable({"precio":.89,"formato":"1 l unidad"}, "l"), (89,1))
        for label in ["450 / 470 g","Aprox. 600 g","500-600 g","1 l","500 g + 50 g","1.034"]:
            self.assertIsNone(comparable({"precio":1,"formato":label}, "kg")[0])

    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_cinco(self, search):
        from supermercados_mcp.ios import search as live
        search.return_value={
            "carrefour":{"error":"ChallengedError"},
            "aldi":{"productos":[{"nombre":"Galletas de avena"}]*13+[
                {"nombre":"Copos de avena integral","formato":"500 g unidad","precio":.73}]},
            "lidl":{"productos":[{"nombre":"Avena","solo_socios":True,"precio":.35,"formato":"500 g"}]}
        }
        result=live("Avena","kg","28001")
        self.assertEqual(result["status"],{"Carrefour":"blocked","Aldi":"ok","Lidl":"members_only"})
        self.assertEqual(result["prices"][0]["cents"],146)
        member = live("Avena","kg","28001",True)
        self.assertEqual(member["status"]["Lidl"],"plus")
        self.assertTrue(member["prices"][-1]["lidlPlus"])

    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_pan(self, search):
        from supermercados_mcp.ios import search as live
        search.return_value = {"carrefour":{"productos":[
            {"nombre":"Pan rallado","precio_por_unidad":"1.00 €/kg"},
            {"nombre":"Pan integral","precio_por_unidad":"2.00 €/kg"}]}}
        result=live("Pan","kg","28001")
        self.assertEqual(result["prices"][0]["cents"],200)
        self.assertEqual(result["status"]["Carrefour"],"national")
        self.assertEqual(live("Pan rallado","kg","28001")["prices"][0]["cents"],100)

    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_solo_reintenta_fallos_de_red(self, search):
        from supermercados_mcp.ios import search as live
        search.side_effect = [
            {"lidl":{"error":"TransportError"}, "carrefour":{"error":"BlockedError"}},
            {"lidl":{"productos":[{"nombre":"Pan brioche","precio":1.49,"formato":"450 g"}]}}]
        result = live("Pan","kg","28001")
        self.assertEqual(search.call_args.args[1], ["lidl"])
        self.assertEqual(result["status"],{"Lidl":"ok","Carrefour":"blocked"})


class Drogueria(unittest.TestCase):
    @patch("supermercados_mcp.ios.tiendas.buscar")
    def test_papel_higienico_sin_toallitas(self, search):
        search.return_value = {"dia": {"productos": [
            {"nombre": "Papel higiénico húmedo Dia 80 unidades", "precio_por_unidad": "0.02 €/ud"},
            {"nombre": "Papel higiénico doble capa Dia 12 rollos", "precio_por_unidad": "0.20 €/ud"},
        ]}}
        self.assertEqual([q["cents"] for q in quotes("Papel higiénico", "ud")], [20])
