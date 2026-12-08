# Test Stan.jl examples.

using DataFrames, Test

TestDir = @__DIR__
ExampleDir = joinpath(TestDir, "..")

import CompatHelperLocal as CHL
CHL.@check()

examples = [

  "../Examples/ARM/Ch03/Kid/kidscore.jl",
  "../Examples/Bernoulli/bernoulli.jl",
  "../Examples/Bernoulli/bernoulli2.jl",
  "../Examples/Binomial/binomial.jl",
  "../Examples/Binormal/binormal.jl",
  
  "../Examples/Chimpanzees/chimpanzees.jl",
  #"../Examples/Chimpanzees/chimpanzees_keyedarray.jl",

  "../Examples/Diagnose/diagnose.jl",
  "../Examples/Dyes/dyes.jl",
  "../Examples/Dyes/dyes_2.jl",
  "../Examples/EightSchools/schools8.jl",

  #"../Examples/RedCardsStudy/redcardstudy.jl",

  "../Examples/WaffleDivorce/waffle_divorce.jl",

  "../Examples/Walkthrough/walkthrough2.jl",
  "../Examples-Stan-Methods/Diagnose/diagnose.jl",
  "../Examples-Stan-Methods/Optimize/optimize.jl",
  "../Examples-Stan-Methods/Generate_Quantities/generate_quantities.jl",
  "../Examples-Stan-Methods/Parse_and_Interpolate/parse.jl",

  #"../Examples-Stan-Methods/Variational/variational.jl",
  "../Examples-Stan-Methods/StanQuap/howell1.jl",
  "../Examples-Test-Cases/Diagnostics/diagnostics.jl",
  "../Examples-Test-Cases/InitThetaDict/init_theta.jl",
  "../Examples-Test-Cases/InitThetaDictArray/init_dict_array.jl",
  "../Examples-Test-Cases/InitThetaFile/init_file.jl",
  "../Examples-Test-Cases/ScalarObs/scalar.jl",
  "../Examples-Test-Cases/ZeroLengthArray/zerolengtharray.jl",

  # Test the examples in the test directory
  
  "Examples/ARM/Ch03/Kid/kidscore.jl",
  "Examples/Bernoulli/bernoulli.jl",
  "Examples/Binomial/binomial.jl",
  "Examples/Binormal/binormal.jl",
  "Examples/Dyes/dyes.jl",
  "Examples/EightSchools/schools8.jl",
  "Examples/InferenceData/inferencedata.jl",
  "Examples/PosteriorDB/posteriordb.jl",

  "Examples-Stan-Methods/Diagnose/diagnose.jl",
  "Examples-Stan-Methods/Optimize/optimize.jl",
  #"Examples-Stan-Methods/Variational/variational.jl",
  "Examples-Stan-Methods/StanQuap/howell1.jl",

  "Examples-Test-Cases/Diagnostics/diagnostics.jl",
  "Examples-Test-Cases/InitThetaDict/init_dict.jl",
  "Examples-Test-Cases/InitThetaDictArray/init_dict_array.jl",
  "Examples-Test-Cases/InitThetaFile/init_file.jl",
  "Examples-Test-Cases/ScalarObs/scalar.jl",
  "Examples-Test-Cases/ZeroLengthArray/zerolengtharray.jl",
  "Examples-Test-Cases/MatrixInput/input_array.jl",
  "Examples-Test-Cases/MatrixInput/input_dict_symbol.jl",
  "Examples-Test-Cases/MatrixInput/input_dict_string.jl",
  "Examples-Test-Cases/MatrixInput/input_nt.jl",
  "Examples-Test-Cases/Cholesky-factor-cov/test_cholesky_factor_cov.jl",

  "Examples-Stan-Methods/Generate_Quantities/generate_quantities.jl",
  "Examples-Stan-Methods/Parse_and_Interpolate/parse.jl",
]

if Int(VERSION.minor) > 8
  #push!(examples, "Examples/BridgeStan/bridgestan.jl")
end

if haskey(ENV, "JULIA_CMDSTAN_HOME") || haskey(ENV, "CMDSTAN")
  println("\nRunning Stan.jl v10.x test examples")

  # Quiet by default: each example's output (displayed tables, @info lines,
  # test failure messages) goes to its own file in test/logs, and only one
  # line per example is printed. Set STAN_TEST_VERBOSE=true for full output.
  verbose = lowercase(get(ENV, "STAN_TEST_VERBOSE", "false")) in ("true", "1", "yes")
  LogDir = joinpath(TestDir, "logs")
  verbose || mkpath(LogDir)

  # Show the relevant part of a failing example's log: from the first test
  # failure onwards, or else (an exception) the last lines before it.
  function print_log_excerpt(logfile; n=40)
    lines = readlines(logfile)
    first_fail = findfirst(l -> occursin(r"Test Failed at|Error During Test", l), lines)
    range = isnothing(first_fail) ? (max(1, length(lines) - n + 1):length(lines)) :
                                    (first_fail:min(length(lines), first_fail + 14))
    println("  ---- $(relpath(logfile, TestDir)), lines $(first(range))-$(last(range)) of $(length(lines)) ----")
    foreach(l -> println("  ", l), lines[range])
    println("  ----")
  end

  @testset "Stan.jl examples" verbose=true begin
    for example in examples
      path = joinpath(TestDir, example)

      # One testset per example, so the summary shows each example's
      # Pass/Total and a failing example doesn't stop the others.
      @testset "$example" begin
        if verbose
          println("\n* $path *\n")
          cd(() -> include(path), TestDir)
        else
          name = replace(replace(example, r"^(\.\./)+" => "top_"), "/" => "_")
          logfile = joinpath(LogDir, replace(name, r"\.jl$" => ".log"))
          println("* $example")
          ok = false
          try
            open(logfile, "w") do io
              redirect_stdio(stdout=io, stderr=io) do
                # Text displays and loggers keep a reference to the original
                # streams, so point both at the log file explicitly.
                pushdisplay(TextDisplay(io))
                try
                  Base.CoreLogging.with_logger(Base.CoreLogging.SimpleLogger(io)) do
                    cd(() -> include(path), TestDir)
                  end
                finally
                  popdisplay()
                end
              end
            end
            # Failed @test results are printed into the log, not thrown.
            ok = !occursin(r"Test Failed at|Error During Test", read(logfile, String))
          finally
            ok || print_log_excerpt(logfile)
          end
        end
      end
    end
  end

  println("Tests completed.")
else
  println("\nCMDSTAN or JULIA_CMDSTAN_HOME not set. Skipping tests")
end
