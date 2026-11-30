-- DP-600 Extended Lab A · Task A.6 · Fix the master data gap found in the live stream
-- Where: warehouse fabrikam_dw > New SQL query.
-- Fill in the values from the product launch note in the lab instructions.

INSERT INTO dim.product
    (product_id, product_name, category, serving, list_price_eur, unit_cost_eur, launched_on)
VALUES
    ('<product-id>', '<product-name>', 'Seasonal', 'hot', 4.70, 1.25, CAST(GETDATE() AS date));

SELECT * FROM dim.product WHERE category = 'Seasonal';
