# Tests de caractérisation — labelers et helpers de formatage
# (correctifs A1, A6, A10 du chantier A).

test_that("label_euro : format français", {
  expect_equal(label_euro(54500), "54 500,00 €")
  expect_equal(label_euro(0), "0,00 €")
  expect_equal(label_euro(c(100, 300)), c("100,00 €", "300,00 €"))
})

test_that("label_euro : NA -> « — », NULL -> character(0) (A1)", {
  expect_equal(label_euro(NA_real_), "—")
  expect_equal(label_euro(c(100, NA, 300)), c("100,00 €", "—", "300,00 €"))
  expect_length(label_euro(NULL), 0)
})

test_that("label_euro_bis : séparateurs en entités HTML", {
  expect_equal(label_euro_bis(54500), "54&nbsp;500,00&nbsp;€")
})

test_that("label_euro_gras : <strong> si montant non nul", {
  expect_equal(label_euro_gras(100), "<strong>100,00 €</strong>")
  expect_equal(label_euro_gras(0), "0,00 €")
})

test_that("label_pourcent : pourcentage français, NA-safe (A6/A10)", {
  expect_equal(label_pourcent(0.1234), "12,3%")
  expect_equal(label_pourcent(0.5), "50,0%")
  expect_equal(label_pourcent(NA_real_), "—")
  expect_equal(label_pourcent(c(0.1, NA)), c("10,0%", "—"))
})

test_that("div_protegee : NA si dénominateur nul ou absent (A10)", {
  expect_equal(div_protegee(5, 2), 2.5)
  expect_true(is.na(div_protegee(5, 0)))
  expect_true(is.na(div_protegee(5, NA_real_)))
  expect_equal(div_protegee(c(1, 2), c(0, 4)), c(NA, 0.5))
})