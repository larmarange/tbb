# Tests de caractérisation — dates (correctifs A5, A15 du chantier A).

test_that("recoder_dates_excel : numéros de série Excel (époque 1900)", {
  expect_equal(recoder_dates_excel(43709), as.Date("2019-09-01"))
})

test_that("recoder_dates_excel : timestamps POSIX (époque 1970)", {
  x <- as.numeric(as.POSIXct("2020-01-01 12:00", tz = "UTC"))
  expect_equal(recoder_dates_excel(x), as.Date("2020-01-01"))
})

test_that("recoder_dates_excel : Date intacte, NA géré (A15 : limite documentée)", {
  d <- as.Date("2020-01-01")
  expect_equal(recoder_dates_excel(d), d)
  expect_true(is.na(recoder_dates_excel(NA_real_)))
})

test_that("format_date_fr : français indépendant de la locale (A5)", {
  expect_equal(format_date_fr(as.Date("2019-09-01")), "1er septembre 2019")
  expect_equal(format_date_fr(as.Date("2019-09-15")), "15 septembre 2019")
  expect_equal(format_date_fr(as.Date("2019-09-15"), abbrevie = TRUE), "15 sept. 2019")
  expect_equal(format_date_fr(as.Date("2020-03-01"), abbrevie = TRUE), "1er mars 2020")
  expect_equal(format_date_fr(NA), NA_character_)
})