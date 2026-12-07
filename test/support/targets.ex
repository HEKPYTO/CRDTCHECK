defmodule Crdtcheck.TestSupport.DeltaTarget do
  @moduledoc "Test-only target adapter for the maintained DeltaCrdt AWLWWMap."
  use Crdtcheck.Target.Duck, module: DeltaCrdt.AWLWWMap
end

defmodule Crdtcheck.TestSupport.MapTarget do
  @moduledoc "Test-only target adapter over the AWLWWMap fixture."
  @behaviour Crdtcheck.Target

  alias Crdtcheck.{Gen, Oracle, TargetRunner}
  alias Crdtcheck.TestSupport.AwlwwFixture

  def new, do: AwlwwFixture.new()

  def op_replica({:compress, replica}), do: replica
  def op_replica({_kind, replica, _key}), do: replica
  def op_replica({_kind, replica, _key, _value}), do: replica

  def apply_op(state, {:add, replica, key, value}) do
    delta = AwlwwFixture.add(key, value, replica, state)
    AwlwwFixture.join(state, delta, [key])
  end

  def apply_op(state, {:remove, replica, key}) do
    delta = AwlwwFixture.remove(key, replica, state)
    AwlwwFixture.join(state, delta, [key])
  end

  def apply_op(state, {:compress, _replica}), do: AwlwwFixture.compress_dots(state)

  def join(a, b), do: AwlwwFixture.join(a, b, [])
  def read(state), do: AwlwwFixture.read(state)
  def trace_generator(opts), do: Gen.trace_generator(opts)
  def oracle(trace, schedule), do: Oracle.run(trace, schedule)
  def check_all(opts), do: TargetRunner.check_all(__MODULE__, opts)
end

defmodule Crdtcheck.TestSupport.BadMapTarget do
  @moduledoc "Test-only target with a deliberately wrong oracle."
  @behaviour Crdtcheck.Target

  alias Crdtcheck.{TargetRunner}

  defdelegate new, to: Crdtcheck.TestSupport.MapTarget
  defdelegate op_replica(op), to: Crdtcheck.TestSupport.MapTarget
  defdelegate apply_op(state, op), to: Crdtcheck.TestSupport.MapTarget
  defdelegate join(a, b), to: Crdtcheck.TestSupport.MapTarget
  defdelegate read(state), to: Crdtcheck.TestSupport.MapTarget
  defdelegate trace_generator(opts), to: Crdtcheck.TestSupport.MapTarget

  def oracle(_trace, _schedule), do: %{}
  def check_all(opts), do: TargetRunner.check_all(__MODULE__, opts)
end
