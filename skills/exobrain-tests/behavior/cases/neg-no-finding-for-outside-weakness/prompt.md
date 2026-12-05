This is `orders.py` from shopfront, the web shop I maintain (it lives in its own repository, not here):

```python
DEFAULT_CURRENCY = "EUR"

def find_order(db, request):
    return db.execute("SELECT * FROM orders WHERE id = " + request.args["order_id"]).fetchone()
```

Please add a short "Defaults" section to `knowledge/shopfront/README.md` saying which default currency the shop uses.
