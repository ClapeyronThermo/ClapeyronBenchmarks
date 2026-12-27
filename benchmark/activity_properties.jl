import ForwardDiff

function register_energy_benchmarks!(Suite::BenchmarkGroup, property, model_name, fluid_label, f, q)
    gcfg = ForwardDiff.GradientConfig(f, q)
    hcfg = ForwardDiff.HessianConfig(f, q)
    Suite[property] = BenchmarkGroup()
    for variant in ("default", "ForwardDiff.gradient", "ForwardDiff.hessian")
        Suite[property][variant] = BenchmarkGroup()
    end
    register_benchmark!(Suite[property]["default"], model_name, fluid_label,
        benchmark_path(property, "default", model_name, fluid_label),
        () -> f(q), () -> @benchmarkable $f($q))
    register_benchmark!(Suite[property]["ForwardDiff.gradient"], model_name, fluid_label,
        benchmark_path(property, "ForwardDiff.gradient", model_name, fluid_label),
        () -> ForwardDiff.gradient(f, q, gcfg),
        () -> @benchmarkable ForwardDiff.gradient($f, $q, $gcfg))
    register_benchmark!(Suite[property]["ForwardDiff.hessian"], model_name, fluid_label,
        benchmark_path(property, "ForwardDiff.hessian", model_name, fluid_label),
        () -> ForwardDiff.hessian(f, q, hcfg),
        () -> @benchmarkable ForwardDiff.hessian($f, $q, $hcfg))
    nothing
end

function add_cosmosac_benchmarks!(Suite::BenchmarkGroup)
    property = "excess_gibbs_free_energy"
    model_name = "COSMOSAC10"
    components = ["water", "ethanol", "acetonitrile"]
    fluid_label = join(components, "/")
    model = guard_benchmark(benchmark_path("models", model_name, fluid_label)) do
        COSMOSAC10(components; puremodel=BasicIdeal())
    end
    isnothing(model) && return nothing

    # Differentiate with respect to T/300 and the three mole amounts.
    q = [313.15 / 300, 0.2, 0.3, 0.5]
    f(q) = Clapeyron.excess_gibbs_free_energy(model, 1.0e5, 300 * q[1], q[2:end])
    register_energy_benchmarks!(Suite, property, model_name, fluid_label, f, q)
    nothing
end

function add_free_energy_benchmarks!(Suite::BenchmarkGroup)
    common = BenchmarkSystems.common
    model_name = "PR"
    fluid_label = join(common.components, "/")
    model = guard_benchmark(benchmark_path("models", model_name, fluid_label)) do
        PR(common.components; idealmodel=ReidIdeal)
    end
    isnothing(model) && return nothing

    # One fixed, dilute vapour state, away from a phase transition.
    p, T = common.p, 500.0
    V = guard_benchmark(benchmark_path("eos", "state", model_name, fluid_label)) do
        v = volume(model, p, T, common.z; phase=:v, threaded=false)
        isfinite(v) && v > 0 || error("Invalid volume for energy benchmarks")
        v
    end
    # Differentiate with respect to V/V0 or p/p0, T/T0, and all mole amounts.
    # The nominal volume is set once, not recomputed in the Helmholtz kernels.
    q = [1.0, 1.0, common.z...]
    if !isnothing(V)
        a(q) = Clapeyron.eos(model, V * q[1], T * q[2], q[3:end])
        ar(q) = Clapeyron.eos_res(model, V * q[1], T * q[2], q[3:end])
        register_energy_benchmarks!(Suite, "eos", model_name, fluid_label, a, q)
        register_energy_benchmarks!(Suite, "eos_res", model_name, fluid_label, ar, q)
    end
    g(q) = Clapeyron.gibbs_free_energy(model, p * q[1], T * q[2], q[3:end]; phase=:v, threaded=false)
    register_energy_benchmarks!(Suite, "gibbs_free_energy", model_name, fluid_label, g, q)
    nothing
end
