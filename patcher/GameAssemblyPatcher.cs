using Mono.Cecil;
using Mono.Cecil.Cil;

internal static class GameAssemblyPatcher
{
    internal const string ConfigFile = "escapists2-lan.txt";

    internal static void Write(string inputPath, string outputPath)
    {
        using var resolver = new DefaultAssemblyResolver();
        resolver.AddSearchDirectory(Path.GetDirectoryName(Path.GetFullPath(inputPath))!);
        using var assembly = AssemblyDefinition.ReadAssembly(inputPath, new ReaderParameters { InMemory = true, AssemblyResolver = resolver });
        var module = assembly.MainModule;
        var getter = module.GetType("NetworkingPeer")?.Properties.SingleOrDefault(p => p.Name == "NameServerHost")?.GetMethod
            ?? throw new InvalidOperationException("This Escapists 2 build has no NetworkingPeer.NameServerHost getter.");

        string[] strings = getter.Body.Instructions.Where(i => i.OpCode == OpCodes.Ldstr)
            .Select(i => (string)i.Operand).ToArray();
        if (!strings.Contains("ns.exitgames.com") || strings.Contains(ConfigFile))
            throw new InvalidOperationException("Unexpected or already modified Photon settings. Use a stock game DLL.");

        var unityAssembly = module.AssemblyReferences.Single(a => a.Name == "UnityEngine");
        var systemPath = new TypeReference("System.IO", "Path", module, module.TypeSystem.CoreLibrary);
        var systemFile = new TypeReference("System.IO", "File", module, module.TypeSystem.CoreLibrary);
        var application = new TypeReference("UnityEngine", "Application", module, unityAssembly);
        var dataPath = new MethodReference("get_dataPath", module.TypeSystem.String, application);
        var combine = new MethodReference("Combine", module.TypeSystem.String, systemPath);
        combine.Parameters.Add(new ParameterDefinition(module.TypeSystem.String));
        combine.Parameters.Add(new ParameterDefinition(module.TypeSystem.String));
        var exists = new MethodReference("Exists", module.TypeSystem.Boolean, systemFile);
        exists.Parameters.Add(new ParameterDefinition(module.TypeSystem.String));
        var readText = new MethodReference("ReadAllText", module.TypeSystem.String, systemFile);
        readText.Parameters.Add(new ParameterDefinition(module.TypeSystem.String));

        var il = getter.Body.GetILProcessor();
        var entry = getter.Body.Instructions[0];
        var fallback = il.Create(OpCodes.Pop);
        il.InsertBefore(entry, il.Create(OpCodes.Call, dataPath));

        il.InsertBefore(entry, il.Create(OpCodes.Ldstr, ConfigFile));
        il.InsertBefore(entry, il.Create(OpCodes.Call, combine));
        il.InsertBefore(entry, il.Create(OpCodes.Dup));
        il.InsertBefore(entry, il.Create(OpCodes.Call, exists));
        il.InsertBefore(entry, il.Create(OpCodes.Brfalse_S, fallback));
        il.InsertBefore(entry, il.Create(OpCodes.Call, readText));
        il.InsertBefore(entry, il.Create(OpCodes.Ret));
        il.InsertBefore(entry, fallback);

        assembly.Write(outputPath);
    }
}
