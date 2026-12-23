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
        search.assert_called_once_with("Avena", stores, "28001", 10)
        self.assertEqual(len(result["status"]), 5)
        self.assertEqual(result["status"]["Carrefour"], "error")
        self.assertEqual(result["status"]["Dia"], "ok")
        self.assertEqual(result["prices"][0]["cents"], 164)
        self.assertEqual(result["prices"][0]["pack"], .5)
        self.assertEqual(live("Avena", "l", "28001")["prices"], [])

    def test_multi_pack(self):
        from supermercados_mcp.ios import size
        self.assertEqual(size("Café molido 2 x 250 g", "kg"), .5)
