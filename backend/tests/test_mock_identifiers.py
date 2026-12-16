from app.services.pey_client import MockPeyClient


def test_mock_identifiers_across_restarts():

    qr_ids = set()
    tx_ids = set()

    # Simulamos 1000 reinicios del proveedor
    for _ in range(1000):

        proveedor = MockPeyClient()

        qr = proveedor.create_qr(
            amount_cents=9000,
            concept="Prueba TikePay",
            expiration_seconds=600,
            num_ref="1234567",
        )

        tx = proveedor.simulate_payment(qr.id)

        assert qr.id not in qr_ids
        assert tx.id not in tx_ids

        qr_ids.add(qr.id)
        tx_ids.add(tx.id)

    assert len(qr_ids) == 1000
    assert len(tx_ids) == 1000
