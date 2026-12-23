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
