defmodule Crdtcheck.Target.Duck do
  @moduledoc """
  One-line `Crdtcheck.Target` adapter for a map-shaped duck CRDT.

  The target module must export `new/0`, `add/3`, `remove/2`, `join/3`, and
  `read/1`. `compress_dots/1` is optional. The adapter uses the kit trace
  generator and the independent map oracle.

      defmodule MyApp.CrdtcheckTarget do
        use Crdtcheck.Target.Duck, module: MyApp.CRDT
      end

  A non-map CRDT needs a custom `Crdtcheck.Target` implementation.
  """

  defmacro __using__(opts) do
    module = Keyword.fetch!(opts, :module)

    quote do
      @behaviour Crdtcheck.Target

      def new, do: unquote(module).new()

      def op_replica(op), do: Crdtcheck.Target.Duck.op_replica(op)

      def apply_op(state, op),
        do: Crdtcheck.Target.Duck.apply_op(unquote(module), state, op)

      def join(a, b), do: Crdtcheck.Target.Duck.join(unquote(module), a, b)

      def read(state), do: unquote(module).read(state)

      def trace_generator(opts), do: Crdtcheck.Gen.trace_generator(opts)

      def oracle(trace, schedule), do: Crdtcheck.Oracle.run(trace, schedule)

      def check_all(opts), do: Crdtcheck.TargetRunner.check_all(__MODULE__, opts)
    end
  end

  @doc false
  def op_replica({:compress, replica}), do: replica
  def op_replica({_kind, replica, _key}), do: replica
  def op_replica({_kind, replica, _key, _value}), do: replica

  @doc false
  def apply_op(module, state, {:add, replica, key, value}) do
    delta = module.add(key, value, replica, state)
    module.join(state, delta, [key])
  end

  def apply_op(module, state, {:remove, replica, key}) do
    delta = module.remove(key, replica, state)
    module.join(state, delta, [key])
  end

  def apply_op(module, state, {:compress, _replica}) do
    if function_exported?(module, :compress_dots, 1),
      do: module.compress_dots(state),
      else: state
  end

  @doc false
  def join(module, a, b) do
    keys = Enum.uniq(Map.keys(module.read(a)) ++ Map.keys(module.read(b)))
    module.join(a, b, keys)
  end
end
