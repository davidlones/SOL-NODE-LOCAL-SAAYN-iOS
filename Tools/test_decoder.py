"""Offline checks against the same spreadsheet engine used for training."""
import unittest
from unittest.mock import patch
from train_calls import model, encode, np


class DecoderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.engine = model()

    def test_restricted_projection(self):
        ids = np.array(encode(self.engine, "Mike is quick. He moves"))
        scores = self.engine.forward(ids)
        self.assertEqual(self.engine.id_to_token[int(scores.argmax())], " quickly")
        rows = [7, 961, 50256]
        np.testing.assert_allclose(self.engine.forward(ids, output_ids=rows),
                                   scores[rows], atol=.002, rtol=.0001)

    def test_eos_and_truncation(self):
        with patch.object(self.engine, 'forward', side_effect=[
                np.array([1, 0]), np.array([0, 1]), np.array([1, 0])]):
            self.assertEqual(self.engine.decode_function([1], [7, 50256]), (7,))
            self.assertEqual(self.engine.decode_function([1], [7, 50256], 1), ())
        for labels in [[1], [50256, 50256], [-1, 50256]]:
            with self.assertRaises(ValueError):
                self.engine.decode_function([1], labels)


if __name__ == '__main__':
    unittest.main()
